;;; Vsgn.CAD tools for AutoCAD
;;; PDF2CAD      turns a vector PDF page into a 1:1 drawing without solid fills
;;; QUICKUNITS   changes the drawing unit, with optional rescaling
;;; SCALE2P      scales objects by two picked points and an exact distance
;;; REMOVESOLIDS finds and deletes solid hatches
;;; QUICKDIM     sets dimension text size, tick mark and precision, saved as a new current style on a red layer
;;; *vsgn-dir* (this folder, ending with /) is set by the loader.
(vl-load-com)

;; ---------- Shared ----------

(defun vsgn:doc () (vla-get-ActiveDocument (vlax-get-acad-object)))

(defun vsgn:plural (n word)
  (strcat (itoa n) " " word (if (= n 1) "" "s")))

;; Objects selected before the command, of the given types ("*" for all), or nil.
;; Call this first of all: undo marks and other calls can clear the selection.
(defun vsgn:preselected (types / ss out i e)
  (setq ss (cond ((ssget "_I")) ((cadr (ssgetfirst)))))
  (if ss
    (progn
      (setq out (ssadd) i 0)
      (repeat (sslength ss)
        (setq e (ssname ss i) i (1+ i))
        (if (wcmatch (cdr (assoc 0 (entget e))) types) (ssadd e out)))
      (if (> (sslength out) 0) out))))

(defun vsgn:start ()
  (vla-StartUndoMark (vsgn:doc))
  (setq *vsgn-echo* (getvar "CMDECHO"))
  (setvar "CMDECHO" 0))

;; Sets a system variable until vsgn:end
(defun vsgn:set-var (name value)
  (setq *vsgn-vars* (cons (cons name (getvar name)) *vsgn-vars*))
  (setvar name value))

(defun vsgn:end ()
  (foreach v *vsgn-vars* (setvar (car v) (cdr v)))
  (setq *vsgn-vars* nil)
  (if *vsgn-saved* (vsgn:restore-layers))
  (vsgn:close-dialog)
  (setvar "CMDECHO" *vsgn-echo*)
  (vla-EndUndoMark (vsgn:doc))
  (princ))

(defun vsgn:failed (msg)
  (vsgn:end)
  (if (not (wcmatch (strcase msg) "*CANCEL*,*QUIT*,*EXIT*"))
    (alert (strcat "Vsgn.CAD could not finish.\n\n" msg))) ; Seen even when the command line is hidden
  (princ))

(defun vsgn:open-dialog (name)
  (setq *vsgn-dcl* (load_dialog (strcat *vsgn-dir* "Vsgn.CAD.dcl")))
  (new_dialog name *vsgn-dcl*))

;; Unlocks every layer. With show = T also thaws them and turns them on.
(defun vsgn:open-layers (show)
  (setq *vsgn-saved* nil)
  (vlax-for lay (vla-get-Layers (vsgn:doc))
    (if (or (= (vla-get-Lock lay) :vlax-true)
            (and show (or (= (vla-get-Freeze lay) :vlax-true)
                          (= (vla-get-LayerOn lay) :vlax-false))))
      (progn
        (setq *vsgn-saved*
          (cons (list lay (vla-get-Lock lay) (vla-get-Freeze lay) (vla-get-LayerOn lay))
                *vsgn-saved*))
        (vla-put-Lock lay :vlax-false)
        (if show
          (progn
            (if (= (vla-get-Freeze lay) :vlax-true) (vla-put-Freeze lay :vlax-false))
            (vla-put-LayerOn lay :vlax-true)))))))

(defun vsgn:restore-layers (/ saved)
  (setq saved *vsgn-saved* *vsgn-saved* nil)
  (foreach s saved
    (vla-put-LayerOn (car s) (cadddr s))
    (if (= (caddr s) :vlax-true) (vla-put-Freeze (car s) :vlax-true))
    (vla-put-Lock (car s) (cadr s))))

(defun vsgn:locked-p (layer)
  (/= 0 (logand 4 (cdr (assoc 70 (tblsearch "LAYER" layer))))))

;; base is in the current UCS
(defun vsgn:scale (ss base factor)
  (sssetfirst nil nil)
  (command "_.SCALE" ss "" "_non" base factor)
  (while (> (getvar "CMDACTIVE") 0) (command "")))

;; (min max) of an object in world coordinates, nil for objects without a size such as rays
(defun vsgn:box (e / a b)
  (if (not (vl-catch-all-error-p
             (vl-catch-all-apply 'vla-GetBoundingBox (list (vlax-ename->vla-object e) 'a 'b))))
    (list (vlax-safearray->list a) (vlax-safearray->list b))))

;; Scales the whole selection as one piece around base. Any object that the SCALE command
;; left as it was is then scaled by itself around the same point. Returns the number that failed.
(defun vsgn:scale-all (ss base factor / i e box boxes world failed)
  (setq i 0 failed 0 world (trans base 1 0))
  (repeat (sslength ss)
    (setq e (ssname ss i) i (1+ i))
    (if (setq box (vsgn:box e)) (setq boxes (cons (cons e box) boxes))))
  (vsgn:scale ss base factor)
  (if (not (equal factor 1.0 1e-9))
    (foreach old boxes
      (if (and (equal (cdr old) (vsgn:box (car old)) 1e-9)
               (not (and (equal (cadr old) world 1e-9) (equal (caddr old) world 1e-9)))
               (vl-catch-all-error-p
                 (vl-catch-all-apply 'vla-ScaleEntity
                   (list (vlax-ename->vla-object (car old)) (vlax-3d-point world) factor))))
        (setq failed (1+ failed)))))
  failed)

;; ---------- PDF to CAD ----------

;; Only usual drawing scales, so that a ramp of 1:12 is not taken for one
(setq *vsgn-scales*
  '(1 2 5 10 15 20 25 30 40 50 75 100 125 150 200 250 300 400 500 750 1000 1250 1500 2000 2500 5000))

(defun vsgn:digit-p (c) (wcmatch c "#"))

;; The 100 of the first usual "1:100" or "1 : 100" in a text, or nil
(defun vsgn:text-scale (s / i n r)
  (while (vl-string-search " " s) (setq s (vl-string-subst "" " " s)))
  (setq i 1)
  (while (and (null r) (< i (strlen s)))
    (if (and (= (substr s i 2) "1:")
             (or (= i 1) (not (vsgn:digit-p (substr s (1- i) 1))))
             (member (setq n (atoi (substr s (+ i 2)))) *vsgn-scales*))
      (setq r n))
    (setq i (1+ i)))
  r)

;; 8400 from "8400", "8,400" or "{\\fArial;8400}", nil when it is no usual dimension in mm
(defun vsgn:text-number (s / i c n)
  (while (setq i (vl-string-search ";" s)) (setq s (substr s (+ i 2))))
  (foreach c '(" " "," "}") (while (vl-string-search c s) (setq s (vl-string-subst "" c s))))
  (setq i 1 n (> (strlen s) 2))
  (while (and n (<= i (strlen s)))
    (setq n (vsgn:digit-p (substr s i 1)) i (1+ i)))
  (if (and n (< (strlen s) 7) (<= 300 (atoi s) 200000)) (atoi s)))

;; Keeps horizontal pieces as (y x1 x2) in hors and vertical ones as (x y1 y2) in vers
(defun vsgn:add-piece (a b / dx dy)
  (setq dx (abs (- (car b) (car a))) dy (abs (- (cadr b) (cadr a))))
  (cond
    ((and (> dy 0) (< dx (* dy 0.001)))
     (setq vers (cons (list (car a) (min (cadr a) (cadr b)) (max (cadr a) (cadr b))) vers)))
    ((and (> dx 0) (< dy (* dx 0.001)))
     (setq hors (cons (list (cadr a) (min (car a) (car b)) (max (car a) (car b))) hors)))))

(defun vsgn:add-pieces (kind data / a)
  (cond
    ((= kind "LINE") (vsgn:add-piece (cdr (assoc 10 data)) (cdr (assoc 11 data))))
    ((= kind "LWPOLYLINE")
     (foreach g data
       (if (= (car g) 10)
         (progn (if a (vsgn:add-piece a (cdr g))) (setq a (cdr g))))))))

;; A dimension text as (value along across height positions): positions are the lines that cross
;; its dimension line, such as extension lines and grid lines
(defun vsgn:dim-text (item / a b w h x y along across size found)
  (vla-GetBoundingBox (vlax-ename->vla-object (car item)) 'a 'b)
  (setq a (vlax-safearray->list a) b (vlax-safearray->list b)
        w (- (car b) (car a)) h (- (cadr b) (cadr a))
        x (/ (+ (car a) (car b)) 2.0) y (/ (+ (cadr a) (cadr b)) 2.0))
  (if (>= w h) (setq along x across y size h) (setq along y across x size w))
  (foreach p (if (>= w h) vers hors)
    (if (and (<= (- (cadr p) (* 4 size)) across) (>= (+ (caddr p) (* 4 size)) across))
      (setq found (cons (car p) found))))
  (list (cdr item) along across size found (>= w h)))

(defun vsgn:nearest (value positions limit / best)
  (foreach p positions
    (if (and (< (abs (- p value)) limit)
             (or (null best) (< (abs (- p value)) (abs (- best value)))))
      (setq best p)))
  best)

;; Largest group of numbers that agree within tol (0.01 = 1%), as (count . average)
(defun vsgn:agree (numbers tol / best n sum)
  (foreach a numbers
    (setq n 0 sum 0.0)
    (foreach b numbers
      (if (< (abs (- b a)) (* a tol)) (setq n (1+ n) sum (+ sum b))))
    (if (or (null best) (> n (car best))) (setq best (cons n (/ sum n)))))
  best)

;; First guess: neighbours in a dimension string are half of both values apart
(defun vsgn:string-guess (texts / d near ratios)
  (foreach a texts
    (setq near nil)
    (foreach b texts
      (setq d (- (cadr b) (cadr a)))
      (if (and (eq (last a) (last b)) (> d (cadddr a))
               (< (abs (- (caddr a) (caddr b))) (* 0.6 (cadddr a)))
               (or (null near) (< d (car near))))
        (setq near (cons d (car b)))))
    (if near (setq ratios (cons (/ (+ (car a) (cdr near)) 2.0 (car near)) ratios))))
  (if ratios (cdr (vsgn:agree ratios 0.02))))

;; Total value over total length of the (value . length) pairs whose ratio is within tol of near
(defun vsgn:overall (pairs near tol / v d)
  (setq v 0.0 d 0.0)
  (foreach p pairs
    (if (< (abs (- (/ (car p) (cdr p)) near)) (* near tol))
      (setq v (+ v (car p)) d (+ d (cdr p)))))
  (if (> d 0) (/ v d) near))

;; Measures every text against the lines around it for a guessed ratio: (agreeing . ratio) or nil
(defun vsgn:measure (texts guess / half p q pairs ratios best near)
  (foreach a texts
    (setq half (/ (car a) 2.0 guess)
          p (vsgn:nearest (- (cadr a) half) (nth 4 a) (cadddr a))
          q (vsgn:nearest (+ (cadr a) half) (nth 4 a) (cadddr a)))
    (if (and p q (> q p))
      (setq pairs (cons (cons (float (car a)) (- q p)) pairs)
            ratios (cons (/ (car a) (- q p)) ratios))))
  (setq best (if ratios (vsgn:agree ratios 0.001)))
  ;; At least three, and most of those that could be measured
  (if (and best (>= (car best) 3) (>= (* 2 (car best)) (length ratios)))
    (progn
      ;; Long dimensions weigh most: they carry the smallest rounding error
      (setq near (vsgn:overall pairs (cdr best) 0.001))
      (cons (car best) (vsgn:overall pairs near 0.0002)))))

(defun vsgn:first (n items / out)
  (foreach i items (if (> n 0) (setq out (cons i out) n (1- n))))
  (reverse out))

(defun vsgn:longer (a b) (> (cdr a) (cdr b)))

;; Real scale from the dimensions on the sheet: (dimensions . scale) or nil
(defun vsgn:dim-scale (/ texts guesses g best try s)
  (foreach i (vsgn:first 60 (vl-sort nums 'vsgn:longer)) (setq texts (cons (vsgn:dim-text i) texts)))
  (if (setq g (vsgn:string-guess texts)) (setq guesses (list g)))
  ;; The scale written on the sheet, also for a sheet printed one or two sizes smaller or larger
  (foreach i scales
    (foreach k '(1.0 1.4142 2.0 0.7071 0.5) (setq guesses (cons (* (car i) unit k) guesses))))
  (foreach i guesses
    (if (and (setq try (vsgn:measure texts i)) (or (null best) (> (car try) (car best))))
      (setq best try)))
  (if best
    (progn
      (setq s (/ (cdr best) unit))
      (foreach n *vsgn-scales* (if (< (abs (- s n)) (* n 0.00001)) (setq s n)))
      (cons (car best) (float s)))))

;; Goes through everything after before: fills ss, scales ((100 . points) ...), lines, nums, hors,
;; vers and the size
(defun vsgn:pdf-scan (before / e data kind n old p)
  (setq ss (ssadd) lines 0 e (if before (entnext before) (entnext)))
  (while e
    (setq data (entget e) kind (cdr (assoc 0 data)))
    (ssadd e ss)
    (if (/= kind "IMAGE") (setq lines (1+ lines)))
    (vsgn:add-pieces kind data)
    (if (and (member kind '("TEXT" "MTEXT")) (setq n (vsgn:text-number (cdr (assoc 1 data)))))
      (setq nums (cons (cons e n) nums)))
    (if (and (member kind '("TEXT" "MTEXT"))
             (setq n (vsgn:text-scale (cdr (assoc 1 data)))))
      (progn
        (setq old (assoc n scales))
        ;; A text with the word SCALE counts most
        (setq p (+ (if old (cdr old) 0)
                   (if (wcmatch (strcase (cdr (assoc 1 data))) "*SCALE*") 100 1)))
        (setq scales (if old (subst (cons n p) old scales) (cons (cons n p) scales)))))
    (if (and (/= kind "IMAGE") (setq p (cdr (assoc 10 data))))
      (setq x1 (if x1 (min x1 (car p)) (car p))
            x2 (if x2 (max x2 (car p)) (car p))
            y1 (if y1 (min y1 (cadr p)) (cadr p))
            y2 (if y2 (max y2 (cadr p)) (cadr p))))
    (setq e (entnext e))))

(defun vsgn:best-scale (/ best)
  (foreach s scales (if (or (null best) (> (cdr s) (cdr best))) (setq best s)))
  (if best (car best)))

;; C:/Plans/A-101.pdf -> C:/Plans/A-101.dwg, or A-101_2.dwg when that exists
(defun vsgn:pdf-dwg (pdf page / base n path)
  (setq base (strcat (vl-filename-directory pdf) "\\" (vl-filename-base pdf)
                     (if (= page 1) "" (strcat "_P" (itoa page))))
        path (strcat base ".dwg")
        n 1)
  (while (findfile path)
    (setq n (1+ n) path (strcat base "_" (itoa n) ".dwg")))
  path)

(defun vsgn:pdf-ok (/ n)
  (setq n (vsgn:tile-size "scale"))
  (if n
    (progn (setq factor n) (done_dialog 1))
    (set_tile "hint" "Enter a scale greater than 0, for example 100.")))

;; Lets the user measure one known distance on the imported sheet. Sets picked.
(defun vsgn:pdf-pick (/ p1 p2 d snap)
  (command "_.ISOLATEOBJECTS" ss "") ; The open drawing may lie underneath
  (vsgn:finish-command)
  (command "_.ZOOM" "_Object" ss "")
  (vsgn:finish-command)
  (setq snap (cdr (assoc "OSMODE" *vsgn-vars*)))
  (setvar "OSMODE" (if (or (= snap 0) (>= snap 16384)) 37 snap)) ; Endpoint, centre, intersection
  (setq p1 (vsgn:try 'getpoint (list "\nFirst point of a known dimension: ")))
  (if p1 (setq p2 (vsgn:try 'getpoint (list p1 "\nSecond point: "))))
  (if (and p2 (> (distance p1 p2) 0))
    (progn
      (initget 6)
      (setq d (vsgn:try 'getdist (list "\nReal distance in millimeters: ")))
      (if d (setq picked (/ d (distance p1 p2) unit)))))
  (setvar "OSMODE" 0))

;; Result of a prompt, nil when it was cancelled with Esc
(defun vsgn:try (fun args / r)
  (setq r (vl-catch-all-apply fun args))
  (if (vl-catch-all-error-p r) nil r))

(defun vsgn:close-dialog ()
  (if *vsgn-dcl* (progn (unload_dialog *vsgn-dcl*) (setq *vsgn-dcl* nil))))

;; Asks for the scale and sets factor. T when OK was pressed.
(defun vsgn:pdf-ask (/ picked text answer)
  (setq text "" answer 2)
  (foreach s scales (setq text (strcat text (if (= text "") "" ", ") "1:" (itoa (car s)))))
  (while (= answer 2)
    (if (vsgn:open-dialog "vsgn_pdf")
      (progn
        (set_tile "found"
          (if best (strcat "Scale written on the sheet: " text) "No scale written on the sheet."))
        (set_tile "real"
          (cond
            (picked (strcat "Measured by you: 1:" (vsgn:num picked)))
            (real (strcat "Measured from " (itoa (car real)) " dimensions: 1:" (vsgn:num (cdr real))))
            (T "No readable dimensions. Use Pick 2 points for an exact result.")))
        (set_tile "scale"
          (cond (picked (vsgn:num picked)) (real (vsgn:num (cdr real))) (best (itoa best)) (T "100")))
        (if (and (not picked) real best (> (abs (- (cdr real) best)) (* best 0.001)))
          (set_tile "hint" "The dimensions differ from the written scale. The dimensions are used."))
        (set_tile "size"
          (strcat "Printed size of the content: " (rtos (* unit (- x2 x1)) 2 0) " x "
                  (rtos (* unit (- y2 y1)) 2 0) " mm"))
        (set_tile "file" (strcat "Saves as: " (vl-filename-base dwg) ".dwg"))
        (action_tile "accept" "(vsgn:pdf-ok)")
        (action_tile "pick" "(done_dialog 2)")
        (mode_tile "scale" 2)
        (setq answer (start_dialog)))
      (setq answer 0))
    (vsgn:close-dialog)
    (if (= answer 2) (vsgn:pdf-pick)))
  (= answer 1))

;; Large list of the PDFs in a folder, with a box to paste a folder or a PDF path into.
;; Sets pdfs and page; T when files were chosen.
(defun vsgn:pdf-file (/ answer folder items filter pick)
  (setq folder (vsgn:pdf-folder (if *vsgn-pdf-dir* *vsgn-pdf-dir* (vsgn:pdf-trim (getvar "DWGPREFIX"))))
        filter "" page 1 answer 2)
  (while (= answer 2)
    (if (vsgn:open-dialog "vsgn_pdf_file")
      (progn
        (set_tile "page" (itoa page))
        (set_tile "filter" filter)
        (vsgn:pdf-show)
        (action_tile "filter" "(vsgn:pdf-show)")
        (action_tile "files" "(if (= $reason 4) (vsgn:pdf-open) (vsgn:pdf-count))") ; 4 = double-click
        (action_tile "all" "(vsgn:pdf-all)")
        (action_tile "browse" "(vsgn:pdf-page) (done_dialog 2)")
        (action_tile "accept" "(vsgn:pdf-file-ok)")
        (mode_tile "path" 2)
        (setq answer (start_dialog)))
      (setq answer 0))
    (vsgn:close-dialog)
    (if (= answer 2)
      (progn
        (setq pick (getfiled "Select a PDF drawing"
                     (if folder (strcat folder "\\") (getvar "DWGPREFIX")) "pdf" 0))
        (if pick (setq pdfs (list pick) answer 1)))))
  (if (= answer 1) (setq *vsgn-pdf-dir* (vl-filename-directory (car pdfs))))
  (= answer 1))

;; "Copy as path" in Windows puts quotes around the path
(defun vsgn:pdf-trim (path)
  (vl-string-right-trim "\\/" (vl-string-trim "\" \t" path)))

;; The folder itself, or the folder of a file; nil when it does not exist
(defun vsgn:pdf-folder (path)
  (cond
    ((= path "") nil)
    ((vl-file-directory-p path) path)
    ((and (/= (vl-filename-directory path) "") (vl-file-directory-p (vl-filename-directory path)))
     (vl-filename-directory path))))

(defun vsgn:pdf-page () (setq page (max 1 (atoi (get_tile "page"))) filter (get_tile "filter")))

(defun vsgn:pdf-date (path / d two)
  (defun two (n) (strcat (if (< n 10) "0" "") (itoa n)))
  (if (setq d (vl-file-systime path))
    (strcat (itoa (car d)) "-" (two (cadr d)) "-" (two (cadddr d)))
    ""))

;; Shows folder in the list. items holds (kind . name) for every row.
(defun vsgn:pdf-show (/ files)
  (vsgn:pdf-page)
  (setq items nil)
  (if folder
    (progn
      (if (/= (vl-filename-directory folder) "") (setq items (list (cons "up" ".."))))
      (foreach d (vl-sort (vl-directory-files folder nil -1) '<)
        (if (not (member d '("." ".."))) (setq items (cons (cons "dir" d) items))))
      (setq files 0)
      (foreach f (vl-sort (vl-directory-files folder "*.pdf" 1) '<)
        (if (or (= filter "") (vl-string-search (strcase filter) (strcase f)))
          (setq items (cons (cons "pdf" f) items) files (1+ files))))
      (setq items (reverse items))))
  (vsgn:fill-list "files" (mapcar 'vsgn:pdf-row items))
  (set_tile "path" (if folder folder ""))
  (set_tile "hint" (if folder (strcat (itoa files) " PDF file(s)") "")))

(defun vsgn:pdf-row (item)
  (cond
    ((= (car item) "up") "[ Up one folder ]")
    ((= (car item) "dir") (strcat "[ " (cdr item) " ]"))
    (T (strcat (cdr item) "\t" (vsgn:pdf-date (strcat folder "\\" (cdr item)))))))

;; Selected rows as a list of numbers
(defun vsgn:pdf-rows () (read (strcat "(" (get_tile "files") ")")))

(defun vsgn:pdf-count (/ n)
  (setq n 0)
  (foreach r (vsgn:pdf-rows) (if (= (car (nth r items)) "pdf") (setq n (1+ n))))
  (set_tile "hint" (strcat (itoa n) " selected")))

(defun vsgn:pdf-all (/ i rows)
  (setq i 0 rows "")
  (foreach item items
    (if (= (car item) "pdf") (setq rows (strcat rows (if (= rows "") "" " ") (itoa i))))
    (setq i (1+ i)))
  (set_tile "files" rows)
  (vsgn:pdf-count))

;; Opens the selected rows: goes into a single folder, or takes the PDFs
(defun vsgn:pdf-open (/ rows item)
  (setq rows (vsgn:pdf-rows) pdfs nil)
  (foreach r rows
    (setq item (nth r items))
    (if (= (car item) "pdf") (setq pdfs (cons (strcat folder "\\" (cdr item)) pdfs))))
  (setq pdfs (reverse pdfs))
  (cond
    ((null rows) (set_tile "hint" "Select one or more PDFs in the list."))
    (pdfs (vsgn:pdf-page) (done_dialog 1))
    ((= (car item) "up") (setq folder (vl-filename-directory folder)) (vsgn:pdf-enter))
    (T (setq folder (strcat folder "\\" (cdr item))) (vsgn:pdf-enter))))

(defun vsgn:pdf-enter () (set_tile "filter" "") (vsgn:pdf-show) (set_tile "files" ""))

;; A new path in the box comes first, then the selected row
(defun vsgn:pdf-file-ok (/ path)
  (setq path (vsgn:pdf-trim (get_tile "path")))
  (cond
    ((= path (if folder folder "")) (vsgn:pdf-open))
    ((vl-file-directory-p path) (setq folder path) (vsgn:pdf-enter))
    ((and (wcmatch (strcase path) "*`.PDF") (/= (vl-filename-directory path) "") (findfile path))
     (vsgn:pdf-page)
     (setq pdfs (list path))
     (done_dialog 1))
    (T (set_tile "hint" "Folder or PDF not found. Check the path."))))

(defun vsgn:finish-command (/ i)
  (setq i 0)
  (while (and (> (getvar "CMDACTIVE") 0) (< i 20)) (command "") (setq i (1+ i)))
  (if (> (getvar "CMDACTIVE") 0) (command)))

;; Turns one page into its own DWG. The page is imported here, scaled, written, and undone again.
;; auto = T works without questions and leaves a sheet with an unsure scale for later.
;; Returns (status dwg note); status is ok, unsure, cancel, scan, empty or unsaved.
(defun vsgn:pdf-convert (pdf page auto / dwg before ss scales lines nums hors vers x1 x2 y1 y2 unit
                         factor real best status note)
  (setq dwg (vsgn:pdf-dwg pdf page) before (entlast) note "")
  (command "_.UNDO" "_Mark")
  (setq *vsgn-marked* T)
  (vsgn:start-vars)
  (princ (strcat "\nImporting " (vl-filename-base pdf) ", please wait..."))
  (command "_.UCS" "_World")
  (command "_.-PDFIMPORT" "_File" pdf (itoa page) "0,0" "1" "0")
  (vsgn:finish-command)
  (vsgn:pdf-scan before)
  (cond
    ((= 0 (sslength ss)) (setq status "empty"))
    ((or (= 0 lines) (null x1)) (setq status "scan"))
    (T
     ;; A sheet is never under 100 mm wide: smaller numbers are inches
     (setq unit (if (< (max (- x2 x1) (- y2 y1)) 100.0) 25.4 1.0)
           real (vsgn:dim-scale)
           best (vsgn:best-scale))
     (cond
       ((and auto (or (null real) (< (car real) 5))) (setq status "unsure"))
       ((if auto (setq factor (cdr real)) (vsgn:pdf-ask))
        (vsgn:scale ss '(0.0 0.0 0.0) (* unit factor))
        (setvar "INSUNITS" 4)
        (setvar "MEASUREMENT" 1)
        (setvar "LUNITS" 2)
        (command "_.-WBLOCK" dwg "" "0,0" ss "")
        (vsgn:finish-command)
        (setq status (if (findfile dwg) "ok" "unsaved")
              note (strcat "1:" (vsgn:num factor)
                     (if auto (strcat ", measured from " (itoa (car real)) " dimensions") "")
                     (if (and best (> (abs (- factor best)) (* best 0.001)))
                       (strcat " (sheet says 1:" (itoa best) ")") ""))))
       (T (setq status "cancel")))))
  (vsgn:pdf-end)
  (list status dwg note))

(defun vsgn:pdf-message (status dwg)
  (cond
    ((= status "empty") "Nothing was imported. Check the page number, and that the PDF is not protected.")
    ((= status "scan") "This page is a scanned image. It has no lines to turn into a CAD drawing.")
    ((= status "unsaved") (strcat "The drawing could not be saved: " dwg))
    ((= status "cancel") "Skipped.")))

(defun vsgn:pdf-launch (dwg / docs)
  (setvar "CMDECHO" *vsgn-echo*) ; Before the other drawing takes over
  (setq docs (vla-get-Documents (vlax-get-acad-object)))
  (vla-Activate (vla-Open docs dwg))
  (vl-catch-all-apply 'vla-ZoomExtents (list (vlax-get-acad-object))))

;; Several files: the sure ones run first without questions, then the others are asked one by one
(defun vsgn:pdf-batch (/ results later r)
  (foreach pdf pdfs
    (setq r (vsgn:pdf-convert pdf page T))
    (if (= (car r) "unsure")
      (setq later (cons pdf later))
      (setq results (cons (cons pdf r) results))))
  (foreach pdf (reverse later)
    (setq results (cons (cons pdf (vsgn:pdf-convert pdf page nil)) results)))
  (vsgn:pdf-results (reverse results)))

(defun vsgn:pdf-result-row (r)
  (strcat (if (= (cadr r) "ok") "Saved" "NOT SAVED") "\t" (vl-filename-base (car r)) "\t"
          (if (= (cadr r) "ok") (cadddr r) (vsgn:pdf-message (cadr r) (caddr r)))))

(defun vsgn:pdf-results (results / n row)
  (setq n 0)
  (foreach r results (if (= (cadr r) "ok") (setq n (1+ n))))
  (if (vsgn:open-dialog "vsgn_pdf_done")
    (progn
      (set_tile "total" (strcat (itoa n) " of " (itoa (length results))
                                " saved 1:1 in millimeters, next to the PDFs."))
      (vsgn:fill-list "results" (mapcar 'vsgn:pdf-result-row results))
      (action_tile "open" "(setq row (get_tile \"results\")) (if (/= row \"\") (done_dialog 2))")
      (action_tile "results" "(if (= $reason 4) (progn (setq row $value) (done_dialog 2)))")
      (if (= 2 (start_dialog)) (setq row (nth (atoi row) results)) (setq row nil))
      (vsgn:close-dialog)
      (if (and row (= (cadr row) "ok")) (vsgn:pdf-launch (caddr row))))))

;; Esc in the middle: also takes the half-done import out of the open drawing
(defun vsgn:pdf-failed (msg)
  (if *vsgn-marked* (progn (setq *vsgn-marked* nil) (command-s "_.UNDO" "_Back")))
  (vsgn:failed msg))

(defun c:PDF2CAD (/ *error* pdfs page r)
  (setq *error* vsgn:pdf-failed *vsgn-echo* (getvar "CMDECHO"))
  (cond
    ((= 0 (getvar "TILEMODE")) (alert "Switch to the Model tab first."))
    ((vsgn:pdf-file)
     (setvar "CMDECHO" 0)
     (if (cdr pdfs)
       (vsgn:pdf-batch)
       (progn
         (setq r (vsgn:pdf-convert (car pdfs) page nil))
         (cond
           ((= (car r) "ok")
            (princ (strcat "\nSaved 1:1 in millimeters: " (cadr r)))
            (vsgn:pdf-launch (cadr r)))
           ((/= (car r) "cancel") (alert (vsgn:pdf-message (car r) (cadr r)))))))
     (setvar "CMDECHO" *vsgn-echo*)))
  (princ))

(defun vsgn:start-vars ()
  (vsgn:set-var "FILEDIA" 0)
  (vsgn:set-var "OSMODE" 0)
  (vsgn:set-var "PDFIMPORTFILTER" 4) ; Everything except solid fills
  (vsgn:set-var "PDFIMPORTMODE" 6))  ; Join segments, keep lineweights, no block

(defun vsgn:pdf-end ()
  (vsgn:close-dialog)
  (command "_.UNDO" "_Back")
  (vsgn:finish-command)
  (foreach v *vsgn-vars* (setvar (car v) (cdr v)))
  (setq *vsgn-vars* nil)
  (setq *vsgn-marked* nil))

;; ---------- Drawing Units ----------

;; name, INSUNITS value, millimeters, metric
(setq *vsgn-units*
  '(("Millimeters" 4 1.0 T)
    ("Centimeters" 5 10.0 T)
    ("Meters" 6 1000.0 T)
    ("Inches" 1 25.4 nil)
    ("Feet" 2 304.8 nil)))

(defun vsgn:unit-index (value / i r)
  (setq i 0)
  (foreach u *vsgn-units*
    (if (= (cadr u) value) (setq r i))
    (setq i (1+ i)))
  r)

(defun vsgn:fill-list (key items)
  (start_list key)
  (foreach i items (add_list i))
  (end_list))

(defun vsgn:units-ok ()
  (if (and (= (get_tile "scale") "1") (null known) (= (get_tile "from") "0"))
    (set_tile "hint" "Choose the unit this drawing was drawn in.")
    (progn
      (setq to (atoi (get_tile "to"))
            from (if known known (1- (atoi (get_tile "from"))))
            rescale (= (get_tile "scale") "1"))
      (done_dialog 1))))

(defun c:QUICKUNITS (/ *error* known from to rescale unit factor ss)
  (setq *error* vsgn:failed)
  (vsgn:start)
  (setq known (vsgn:unit-index (getvar "INSUNITS")))
  (if (vsgn:open-dialog "vsgn_units")
    (progn
      (set_tile "current"
        (strcat "Current unit: "
          (cond (known (car (nth known *vsgn-units*)))
                ((= 0 (getvar "INSUNITS")) "not set")
                (T (strcat "INSUNITS " (itoa (getvar "INSUNITS")))))))
      (if known
        (progn (vsgn:fill-list "from" (list (car (nth known *vsgn-units*))))
               (mode_tile "from" 1))
        (vsgn:fill-list "from" (cons "(choose)" (mapcar 'car *vsgn-units*))))
      (vsgn:fill-list "to" (mapcar 'car *vsgn-units*))
      (set_tile "from" "0")
      (set_tile "to" (itoa (if known known 0)))
      (if (= 0 (getvar "TILEMODE"))
        (progn (mode_tile "scale" 1)
               (set_tile "hint" "Switch to the Model tab to scale objects."))
        (set_tile "hint" "Leave unchecked to change the unit setting only."))
      (action_tile "accept" "(vsgn:units-ok)")
      (if (= 1 (start_dialog))
        (progn
          (setq unit (nth to *vsgn-units*))
          (if rescale
            (progn
              (setq factor (/ (caddr (nth from *vsgn-units*)) (caddr unit)))
              (if (and (not (equal factor 1.0 1e-12))
                       (setq ss (ssget "_X" '((410 . "Model")))))
                (progn
                  (vsgn:open-layers T)
                  (vsgn:scale ss (trans '(0.0 0.0 0.0) 0 1) factor)
                  (vsgn:restore-layers)
                  (princ (strcat "\n" (vsgn:plural (sslength ss) "object") " scaled by "
                                 (rtos factor 2 8)
                                 ". Check viewport scales and dimension text size."))))))
          (setvar "INSUNITS" (cadr unit))
          ;; Feet-and-inches display only makes sense for inch drawings
          (if (and (cadddr unit) (member (getvar "LUNITS") '(3 4)))
            (progn (setvar "LUNITS" 2)
                   (princ "\nLength display changed to Decimal.")))
          (princ (strcat "\nDrawing units: " (car unit)))))))
  (vsgn:end))

;; ---------- Scale by 2 Points ----------

(defun vsgn:unlocked (ss / out i e)
  (setq out (ssadd) i 0)
  (repeat (sslength ss)
    (setq e (ssname ss i) i (1+ i))
    (if (not (vsgn:locked-p (cdr (assoc 8 (entget e))))) (ssadd e out)))
  out)

(defun c:SCALE2P (/ *error* all ss p1 p2 old new failed)
  (setq *error* vsgn:failed)
  (setq all (vsgn:preselected "*"))
  (vsgn:start)
  (if (null all)
    (progn
      ;; With PICKADD 0 every click would replace the objects picked before
      (if (= 0 (getvar "PICKADD")) (vsgn:set-var "PICKADD" 1))
      (princ "\nSelect objects to scale, then press Enter: ")
      (setq all (ssget))))
  (if all (setq ss (vsgn:unlocked all)))
  (cond
    ((null all) (princ "\nNothing selected."))
    ((= 0 (sslength ss)) (princ "\nAll selected objects are on locked layers."))
    (T
     (sssetfirst nil nil)
     (if (< (sslength ss) (sslength all))
       (princ (strcat "\n" (vsgn:plural (- (sslength all) (sslength ss)) "object")
                      " on locked layers ignored.")))
     (if (and (setq p1 (getpoint "\nSpecify first point (stays in place): "))
              (setq p2 (getpoint p1 "\nSpecify second point: ")))
       (progn
         (setq old (distance p1 p2))
         (if (< old 1e-9)
           (princ "\nThe two points are the same. Nothing was scaled.")
           (progn
             (if (not (equal (caddr p1) (caddr p2) 1e-6))
               (princ "\nNote: the points have different Z values. The 3D distance is used."))
             (initget 7)
             (setq new (getdist (strcat "\nCurrent distance = " (rtos old)
                                        ". Enter new distance: ")))
             (setq failed (vsgn:scale-all ss p1 (/ new old)))
             (if (> failed 0)
               (alert (strcat (vsgn:plural failed "object") " could not be scaled.")))
             (princ (strcat "\n" (vsgn:plural (- (sslength ss) failed) "object") " scaled: "
                            (rtos old) " -> " (rtos new)
                            " (factor " (rtos (/ new old) 2 8) ")"))))))))
  (vsgn:end))

;; ---------- Remove Solids ----------

;; Solid fill, not a gradient
(defun vsgn:solid-p (data)
  (and (= (cdr (assoc 0 data)) "HATCH")
       (= (cdr (assoc 70 data)) 1)
       (/= (cdr (assoc 450 data)) 1)))

(defun vsgn:add-solid (e data place)
  (if (vsgn:solid-p data)
    (setq found (cons (list e place (vsgn:locked-p (cdr (assoc 8 data)))) found))))

;; List of (entity place locked). Xrefs and generated dimension and table graphics are left alone.
(defun vsgn:find-solids (/ found ss i data blk name e)
  (if (setq ss (ssget "_X" '((0 . "HATCH"))))
    (progn
      (setq i 0)
      (repeat (sslength ss)
        (setq e (ssname ss i) i (1+ i) data (entget e))
        (vsgn:add-solid e data
          (if (= (strcase (cdr (assoc 410 data))) "MODEL") "model" "layout")))))
  (setq blk (tblnext "BLOCK" T))
  (while blk
    (setq name (strcase (cdr (assoc 2 blk))))
    (if (and (= 0 (logand 60 (cdr (assoc 70 blk))))
             (not (wcmatch name "*|*,`*D*,`*T*,`*MODEL_SPACE*,`*PAPER_SPACE*")))
      (progn
        (setq e (cdr (assoc -2 blk)))
        (while e
          (vsgn:add-solid e (entget e) "block")
          (setq e (entnext e)))))
    (setq blk (tblnext "BLOCK")))
  found)

(defun vsgn:count (place / n)
  (setq n 0)
  (foreach f found (if (= (cadr f) place) (setq n (1+ n))))
  n)

;; Reads the check boxes into chosen and shows how many will go
(defun vsgn:solids-update (/ places)
  (foreach key '("model" "layout" "block")
    (if (= (get_tile key) "1") (setq places (cons key places))))
  (setq chosen nil)
  (foreach f found
    (if (and (member (cadr f) places)
             (or (not (caddr f)) (= (get_tile "locked") "1")))
      (setq chosen (cons f chosen))))
  (set_tile "count" (strcat (itoa (length chosen)) " will be deleted."))
  (mode_tile "accept" (if chosen 0 1)))

(defun c:REMOVESOLIDS (/ *error* found chosen locked n deleted)
  (setq *error* vsgn:failed)
  (vsgn:start)
  (setq found (vsgn:find-solids))
  (cond
    ((null found) (alert "No solid hatches found in this drawing."))
    ((vsgn:open-dialog "vsgn_solids")
     (set_tile "total"
       (strcat (itoa (length found)) " found: " (itoa (vsgn:count "model")) " in model space, "
               (itoa (vsgn:count "layout")) " in layouts, " (itoa (vsgn:count "block")) " in blocks"))
     (foreach key '("model" "layout" "block")
       (setq n (vsgn:count key))
       (set_tile key (if (> n 0) "1" "0"))
       (if (= n 0) (mode_tile key 1))
       (action_tile key "(vsgn:solids-update)"))
     (foreach f found (if (caddr f) (setq locked T)))
     (if (not locked) (mode_tile "locked" 1))
     (action_tile "locked" "(vsgn:solids-update)")
     (action_tile "accept" "(done_dialog 1)")
     (vsgn:solids-update)
     (if (= 1 (start_dialog))
       (progn
         (vsgn:open-layers nil)
         (setq deleted 0)
         (foreach f chosen
           (if (not (vl-catch-all-error-p
                      (vl-catch-all-apply 'vla-Delete (list (vlax-ename->vla-object (car f))))))
             (setq deleted (1+ deleted))))
         (vsgn:restore-layers)
         (vla-Regen (vsgn:doc) 1) ; Inserts keep the old graphics until a regen
         (princ (strcat "\n" (itoa deleted) " solid hatch(es) deleted, "
                        (itoa (- (length found) deleted)) " kept."))))))
  (vsgn:end))

;; ---------- Quick Dim Style ----------

(setq *vsgn-dim-layer* "VSGN-DIM"
      *vsgn-dim-font* "VSGN-ARIAL")

;; 2.5000 -> 2.5, whatever DIMZIN is
(defun vsgn:num (v / s)
  (setq s (rtos v 2 4))
  (if (wcmatch s "*.*")
    (progn
      (while (= (substr s (strlen s)) "0") (setq s (substr s 1 (1- (strlen s)))))
      (if (= (substr s (strlen s)) ".") (setq s (substr s 1 (1- (strlen s)))))))
  s)

;; Positive number from a dialog box, or nil. Accepts 2,5 as well as 2.5.
(defun vsgn:tile-size (key / v)
  (setq v (distof (vl-string-subst "." "," (get_tile key)) 2))
  (if (and v (> v 0)) v))

(defun vsgn:get-or (fun obj default / v)
  (setq v (vl-catch-all-apply fun (list obj)))
  (if (vl-catch-all-error-p v) default v))

(defun vsgn:group (code rec default)
  (if (assoc code rec) (cdr (assoc code rec)) default))

;; Tick marks: label, DIMBLK value, ActiveX arrowhead type, ending in the style name
(setq *vsgn-marks*
  '(("Closed filled" "." 0 "Closed")
    ("Architectural tick" "_ARCHTICK" 4 "ArchTick")
    ("Oblique" "_OBLIQUE" 5 "Oblique")
    ("Dot" "_DOT" 3 "Dot")
    ("Dot small" "_DOTSMALL" 11 "DotSmall")
    ("Dot blank" "_DOTBLANK" 12 "DotBlank")
    ("Open" "_OPEN" 6 "Open")
    ("Open 30" "_OPEN30" 10 "Open30")
    ("Right angle" "_OPEN90" 9 "Open90")
    ("Closed blank" "_CLOSEDBLANK" 1 "ClosedBlank")
    ("Integral" "_INTEGRAL" 18 "Integral")
    ("None" "_NONE" 19 "None")))

;; "", "." -> "." and "ArchTick", "_ArchTick" -> "_ARCHTICK"
(defun vsgn:mark-name (block)
  (setq block (strcase block))
  (cond ((member block '("" ".")) ".")
        ((= (substr block 1 1) "_") block)
        (T (strcat "_" block))))

;; Row of the tick mark in use, 0 when it is not in the list
(defun vsgn:mark-index (obj / kind block i row)
  (if obj
    (setq kind (vsgn:get-or 'vla-get-Arrowhead1Type obj
                 (vsgn:get-or 'vla-get-ArrowheadType obj nil))))
  (if (null kind)
    (setq block (if (> (getvar "DIMTSZ") 0) "_OBLIQUE" (vsgn:mark-name (getvar "DIMBLK")))))
  (setq i 0 row 0)
  (foreach m *vsgn-marks*
    (if (if kind (= kind (caddr m)) (= block (cadr m))) (setq row i))
    (setq i (1+ i)))
  row)

;; Style name without the _T.. ending that this tool adds
(defun vsgn:dim-base (name / i base)
  (setq i 2)
  (while (and (null base) (< i (strlen name)))
    (if (wcmatch (substr name i) "_T#*_P#*,_T#*_A#*") (setq base (substr name 1 (1- i))))
    (setq i (1+ i)))
  (if base base name))

;; Reads the dialog and proposes a style name
(defun vsgn:dim-update ()
  (setq txt (vsgn:tile-size "text")
        dec (atoi (get_tile "precision"))
        mark (nth (atoi (get_tile "mark")) *vsgn-marks*))
  (set_tile "hint" (if txt "" "Enter a text size greater than 0."))
  (if (and txt (not named))
    (set_tile "name"
      (strcat base "_T" (vsgn:num txt) "_P" (itoa dec) "_" (cadddr mark)))))

(defun vsgn:same-num (code rec default value)
  (equal (vsgn:group code rec default) value 1e-6))

(defun vsgn:record-name (code rec / data)
  (if (and (assoc code rec) (setq data (entget (cdr (assoc code rec)))))
    (strcase (cdr (assoc 2 data)))
    ""))

;; T when the existing style already has these settings
(defun vsgn:dim-same-p (rec)
  (and (vsgn:same-num 140 rec 0.18 txt)
       (vsgn:same-num 41 rec 0.18 (/ txt 2.0))
       (vsgn:same-num 147 rec 0.09 (/ txt 2.0))
       (vsgn:same-num 46 rec 0.0 (/ txt 2.0))
       (vsgn:same-num 44 rec 0.18 (/ txt 2.0))
       (vsgn:same-num 142 rec 0.0 0.0)
       (or (vsgn:same-num 40 rec 1.0 1.0) (vsgn:same-num 40 rec 1.0 0.0)) ; 0 = annotative
       (= (vsgn:group 271 rec 4) dec)
       (= (vsgn:group 73 rec 1) 0)
       (= (vsgn:record-name 340 rec) *vsgn-dim-font*)
       (= (vsgn:mark-name (vsgn:record-name 342 rec)) (cadr mark))))

(defun vsgn:dim-ok (/ old)
  (vsgn:dim-update)
  (setq name (get_tile "name")
        old (tblobjname "DIMSTYLE" name))
  (cond
    ((null txt))
    ((not (snvalid name)) (set_tile "hint" "This style name is not valid."))
    ;; A name proposed by this tool is one of its own styles, which is brought up to date
    ((and named old (not (vsgn:dim-same-p (entget old))))
     (set_tile "hint" "This name is used by a style with other settings. Enter another name."))
    (T (done_dialog 1))))

;; Own text style, so that the drawing's other text keeps its font.
;; Height 0 lets the dimension style set the text size.
(defun vsgn:arial-style (/ style)
  (setq style (vla-Add (vla-get-TextStyles (vsgn:doc)) *vsgn-dim-font*))
  (vla-SetFont style "Arial" :vlax-false :vlax-false 0 34)
  (vla-put-Height style 0.0)
  *vsgn-dim-font*)

;; source: the picked dimension or the drawing, both with their overrides.
;; The new style starts as a copy, becomes current, gets its settings and is saved again.
(defun vsgn:make-dim-style (source)
  (if (null (tblobjname "DIMSTYLE" name))
    (vla-CopyFrom (vla-Add (vla-get-DimStyles (vsgn:doc)) name) source))
  (command "_.-DIMSTYLE" "_Restore" name)
  (setvar "DIMTXSTY" (vsgn:arial-style))
  (setvar "DIMTXT" txt)
  (setvar "DIMASZ" (/ txt 2.0))   ; Tick size
  (if (= 0 (getvar "DIMANNO")) (setvar "DIMSCALE" 1.0))
  (setvar "DIMGAP" (/ txt 2.0))   ; Offset from dimension line
  (setvar "DIMDLE" (/ txt 2.0))   ; Extend beyond ticks
  (setvar "DIMEXE" (/ txt 2.0))   ; Extend beyond dimension lines
  (setvar "DIMTIH" 0)             ; Text aligned with the dimension line, inside
  (setvar "DIMTOH" 0)             ; and outside the extension lines
  (setvar "DIMTSZ" 0.0)           ; Use the tick mark below
  (setvar "DIMSAH" 0)             ; Same mark at both ends
  (setvar "DIMBLK" (cadr mark))
  (setvar "DIMDEC" dec)
  (foreach var '("DIMCLRD" "DIMCLRE" "DIMCLRT") (setvar var 256)) ; Colour of the layer
  (command "_.-DIMSTYLE" "_Save" name "_Yes")
  (while (> (getvar "CMDACTIVE") 0) (command "")))

(defun vsgn:make-dim-layer ()
  (if (null (tblsearch "LAYER" *vsgn-dim-layer*))
    (vla-put-Color (vla-Add (vla-get-Layers (vsgn:doc)) *vsgn-dim-layer*) 1)))

(defun c:QUICKDIM (/ *error* all ss obj base txt scl dec mark named name i)
  (setq *error* vsgn:failed)
  (setq all (vsgn:preselected "*DIMENSION"))
  (vsgn:start)
  (sssetfirst nil nil)
  (if (null all)
    (progn
      (princ "\nSelect dimensions to change, or press Enter for new dimensions only: ")
      (setq all (ssget '((0 . "*DIMENSION"))))))
  (if all (setq ss (vsgn:unlocked all)))
  (cond
    ((and all (= 0 (sslength ss)))
     (princ "\nAll selected dimensions are on locked layers."))
    ((vsgn:open-dialog "vsgn_dim")
     (if ss (setq obj (vlax-ename->vla-object (ssname ss 0))))
     (setq base (vsgn:dim-base (if obj (vla-get-StyleName obj) (getvar "DIMSTYLE")))
           txt (if obj (vsgn:get-or 'vla-get-TextHeight obj (getvar "DIMTXT")) (getvar "DIMTXT"))
           scl (if obj (vsgn:get-or 'vla-get-ScaleFactor obj (getvar "DIMSCALE")) (getvar "DIMSCALE"))
           dec (if obj (vsgn:get-or 'vla-get-PrimaryUnitsPrecision obj (getvar "DIMDEC")) (getvar "DIMDEC")))
     ;; The new style has scale 1, so start from the size as it looks now
     (if (> scl 0) (setq txt (* txt scl)))
     (set_tile "target"
       (if ss (strcat (vsgn:plural (sslength ss) "dimension") " selected, and new dimensions")
         "New dimensions only"))
     (set_tile "text" (vsgn:num txt))
     (vsgn:fill-list "precision"
       '("0" "0.0" "0.00" "0.000" "0.0000" "0.00000" "0.000000" "0.0000000" "0.00000000"))
     (set_tile "precision" (itoa dec))
     (set_tile "layer" (strcat "Layer: " *vsgn-dim-layer*))
     (vsgn:fill-list "mark" (mapcar 'car *vsgn-marks*))
     (set_tile "mark" (itoa (vsgn:mark-index obj)))
     (vsgn:dim-update)
     (foreach key '("text" "mark" "precision") (action_tile key "(vsgn:dim-update)"))
     (action_tile "name" "(setq named T)")
     (action_tile "accept" "(vsgn:dim-ok)")
     (mode_tile "text" 2)
     (if (= 1 (start_dialog))
       (progn
         (if (or (null (tblobjname "DIMSTYLE" name))
                 (not (vsgn:dim-same-p (entget (tblobjname "DIMSTYLE" name)))))
           (vsgn:make-dim-style (if obj obj (vsgn:doc))))
         (command "_.-DIMSTYLE" "_Restore" name)
         (vsgn:make-dim-layer)
         (setvar "DIMLAYER" *vsgn-dim-layer*)
         (if ss
           (progn
             (command "_.-DIMSTYLE" "_Apply" ss "")
             (setq i 0)
             (repeat (sslength ss)
               (vla-put-Layer (vlax-ename->vla-object (ssname ss i)) *vsgn-dim-layer*)
               (setq i (1+ i)))
             (princ (strcat "\n" (vsgn:plural (sslength ss) "dimension") " changed."))))
         (princ (strcat "\nCurrent dimension style: " name ". New dimensions go on layer "
                        *vsgn-dim-layer* "."))))))
  (vsgn:end))

;; DIMLAYER only works for the DIM command. This does the same for the older dimension commands,
;; and only in drawings where QUICKDIM has set DIMLAYER.
(setq *vsgn-dim-commands*
  '("DIMLINEAR" "DIMALIGNED" "DIMANGULAR" "DIMRADIUS" "DIMDIAMETER" "DIMARC" "DIMORDINATE"
    "DIMJOGGED" "DIMCONTINUE" "DIMBASELINE" "QDIM"))

(defun vsgn:dim-start (reactor args / layer)
  (if (and (member (strcase (car args)) *vsgn-dim-commands*)
           (= (strcase (getvar "DIMLAYER")) *vsgn-dim-layer*)
           (/= (strcase (getvar "CLAYER")) *vsgn-dim-layer*)
           (setq layer (tblsearch "LAYER" *vsgn-dim-layer*))
           (= 0 (logand 1 (cdr (assoc 70 layer))))) ; A frozen layer cannot be current
    (progn (setq *vsgn-clayer* (getvar "CLAYER"))
           (setvar "CLAYER" *vsgn-dim-layer*))))

(defun vsgn:dim-end (reactor args)
  (if (and *vsgn-clayer* (member (strcase (car args)) *vsgn-dim-commands*))
    (progn (setvar "CLAYER" *vsgn-clayer*)
           (setq *vsgn-clayer* nil))))

(if *vsgn-dim-reactor* (vlr-remove *vsgn-dim-reactor*)) ; Loaded again by Reload
(setq *vsgn-dim-reactor*
  (vlr-command-reactor nil
    '((:vlr-commandWillStart . vsgn:dim-start)
      (:vlr-commandEnded . vsgn:dim-end)
      (:vlr-commandCancelled . vsgn:dim-end)
      (:vlr-commandFailed . vsgn:dim-end))))

(princ)
