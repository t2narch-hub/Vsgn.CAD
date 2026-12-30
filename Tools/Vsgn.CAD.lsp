;;; Vsgn.CAD tools for AutoCAD
;;; QUICKUNITS   changes the drawing unit, with optional rescaling
;;; SCALE2P      scales objects by two picked points and an exact distance
;;; REMOVESOLIDS finds and deletes solid hatches
;;; *vsgn-dir* (this folder, ending with /) is set by the loader.
(vl-load-com)

;; ---------- Shared ----------

(defun vsgn:doc () (vla-get-ActiveDocument (vlax-get-acad-object)))

(defun vsgn:plural (n word)
  (strcat (itoa n) " " word (if (= n 1) "" "s")))

(defun vsgn:start ()
  (vla-StartUndoMark (vsgn:doc))
  (setq *vsgn-echo* (getvar "CMDECHO"))
  (setvar "CMDECHO" 0))

(defun vsgn:end ()
  (if *vsgn-saved* (vsgn:restore-layers))
  (if *vsgn-dcl* (progn (unload_dialog *vsgn-dcl*) (setq *vsgn-dcl* nil)))
  (setvar "CMDECHO" *vsgn-echo*)
  (vla-EndUndoMark (vsgn:doc))
  (princ))

(defun vsgn:failed (msg)
  (vsgn:end)
  (if (not (wcmatch (strcase msg) "*CANCEL*,*QUIT*,*EXIT*"))
    (princ (strcat "\nVsgn.CAD error: " msg)))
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

(defun c:SCALE2P (/ *error* all ss p1 p2 old new)
  (setq *error* vsgn:failed)
  (vsgn:start)
  (setq all (ssget "_I"))
  (if (null all)
    (progn (princ "\nSelect objects to scale: ") (setq all (ssget))))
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
             (vsgn:scale ss p1 (/ new old))
             (princ (strcat "\n" (vsgn:plural (sslength ss) "object") " scaled: "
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

(princ)
