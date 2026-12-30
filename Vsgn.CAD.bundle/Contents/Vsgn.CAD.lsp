;;; Vsgn.CAD 1.0.1
;;; DONVI : doi don vi ban ve (INSUNITS), tuy chon scale doi tuong theo
;;; SC2P  : pick 2 diem, nhap kich thuoc dung, scale doi tuong da chon
;;; Chu trong file de khong dau de moi doi AutoCAD doc dung.
(vl-load-com)

;; (keyword  INSUNITS  so mm trong 1 don vi  ten)
(setq *vsgn-units*
  '(("MM"   4 1.0    "mm")
    ("Cm"   5 10.0   "cm")
    ("Met"  6 1000.0 "m")
    ("Inch" 1 25.4   "inch")
    ("Feet" 2 304.8  "feet")))

(defun vsgn:doc () (vla-get-ActiveDocument (vlax-get-acad-object)))

(defun vsgn:unit-by-code (code / r)
  (foreach u *vsgn-units* (if (= (cadr u) code) (setq r u)))
  r)

(defun vsgn:ask-unit (msg)
  (initget "MM Cm Met Inch Feet")
  (assoc (getkword (strcat "\n" msg " [MM/Cm/Met/Inch/Feet]: ")) *vsgn-units*))

(defun vsgn:finish-command ()
  (while (> (getvar "CMDACTIVE") 0) (command "")))

;; Bat, tan bang, mo khoa moi layer; tra ve trang thai cu
(defun vsgn:open-layers (doc / saved)
  (vlax-for lay (vla-get-Layers doc)
    (if (or (= (vla-get-Lock lay) :vlax-true)
            (= (vla-get-Freeze lay) :vlax-true)
            (= (vla-get-LayerOn lay) :vlax-false))
      (progn
        (setq saved (cons (list lay (vla-get-Lock lay) (vla-get-Freeze lay)
                                (vla-get-LayerOn lay))
                          saved))
        (vla-put-Lock lay :vlax-false)
        (if (= (vla-get-Freeze lay) :vlax-true) (vla-put-Freeze lay :vlax-false))
        (vla-put-LayerOn lay :vlax-true))))
  saved)

(defun vsgn:restore-layers (saved)
  (foreach s saved
    (vla-put-LayerOn (car s) (cadddr s))
    (if (= (caddr s) :vlax-true) (vla-put-Freeze (car s) :vlax-true))
    (vla-put-Lock (car s) (cadr s))))

;; Bo doi tuong nam tren layer khoa
(defun vsgn:unlocked (ss / out i e)
  (setq out (ssadd) i 0)
  (repeat (sslength ss)
    (setq e (ssname ss i) i (1+ i))
    (if (= 0 (logand 4 (cdr (assoc 70 (tblsearch "LAYER" (cdr (assoc 8 (entget e))))))))
      (ssadd e out)))
  out)

(defun c:DONVI (/ *error* doc echo saved cur src new ans k ss)
  (setq doc (vsgn:doc) echo (getvar "CMDECHO"))
  (defun *error* (msg)
    (if saved (vsgn:restore-layers saved))
    (setvar "CMDECHO" echo)
    (vla-EndUndoMark doc)
    (if (not (wcmatch (strcase msg) "*CANCEL*,*QUIT*,*EXIT*"))
      (princ (strcat "\nLoi: " msg)))
    (princ))
  (vla-StartUndoMark doc)
  (setvar "CMDECHO" 0)
  (setq cur (vsgn:unit-by-code (getvar "INSUNITS")))
  (princ (strcat "\nDon vi hien tai: "
                 (cond (cur (cadddr cur))
                       ((= 0 (getvar "INSUNITS")) "chua dat (unitless)")
                       (t (strcat "INSUNITS = " (itoa (getvar "INSUNITS")))))))
  (setq new (vsgn:ask-unit "Chon don vi moi"))
  (if new
    (progn
      (if (not (equal cur new))
        (progn
          (initget "Khong Co")
          (setq ans (getkword "\nScale toan bo doi tuong trong Model theo don vi moi? [Khong/Co] <Khong>: "))))
      (cond
        ((and (= ans "Co") (= 0 (getvar "TILEMODE")))
         (princ "\nHay chuyen sang tab Model roi chay lai. Chua thay doi gi."))
        ((and (= ans "Co")
              (null (setq src (if cur cur (vsgn:ask-unit "Ban ve dang duoc ve theo don vi nao")))))
         (princ "\nChua chon don vi goc. Chua thay doi gi."))
        (t
         (if (= ans "Co")
           (progn
             (setq k (/ (caddr src) (caddr new)))
             (if (and (not (equal k 1.0 1e-12))
                      (setq ss (ssget "_X" '((410 . "Model")))))
               (progn
                 (setq saved (vsgn:open-layers doc))
                 (sssetfirst nil nil)
                 (command "_.SCALE" ss "" "_non" (trans '(0.0 0.0 0.0) 0 1) k)
                 (vsgn:finish-command)
                 (vsgn:restore-layers saved)
                 (setq saved nil)
                 (princ (strcat "\nDa scale " (itoa (sslength ss))
                                " doi tuong, he so " (rtos k 2 8)
                                ". Kiem tra lai ti le viewport va co chu dim."))))))
         (setvar "INSUNITS" (cadr new))
         ;; Kieu hien thi feet-inch chi hop voi ban ve inch
         (if (and (member (car new) '("MM" "Cm" "Met"))
                  (member (getvar "LUNITS") '(3 4)))
           (progn (setvar "LUNITS" 2)
                  (princ "\nDa doi kieu hien thi so sang Decimal.")))
         (princ (strcat "\nDon vi ban ve: " (cadddr new)))))))
  (setvar "CMDECHO" echo)
  (vla-EndUndoMark doc)
  (princ))

(defun c:SC2P (/ *error* doc echo all ss p1 p2 old new)
  (setq doc (vsgn:doc) echo (getvar "CMDECHO"))
  (defun *error* (msg)
    (setvar "CMDECHO" echo)
    (vla-EndUndoMark doc)
    (if (not (wcmatch (strcase msg) "*CANCEL*,*QUIT*,*EXIT*"))
      (princ (strcat "\nLoi: " msg)))
    (princ))
  (vla-StartUndoMark doc)
  (setvar "CMDECHO" 0)
  (setq all (ssget "_I"))
  (if (null all)
    (progn (princ "\nChon doi tuong can scale: ") (setq all (ssget))))
  (if all (setq ss (vsgn:unlocked all)))
  (cond
    ((null all) (princ "\nChua chon doi tuong."))
    ((= 0 (sslength ss)) (princ "\nTat ca doi tuong deu nam tren layer khoa."))
    (t
     (sssetfirst nil nil)
     (if (< (sslength ss) (sslength all))
       (princ (strcat "\nBo qua " (itoa (- (sslength all) (sslength ss)))
                      " doi tuong tren layer khoa.")))
     (if (and (setq p1 (getpoint "\nDiem thu nhat (diem goc, giu nguyen vi tri): "))
              (setq p2 (getpoint p1 "\nDiem thu hai: ")))
       (progn
         (setq old (distance p1 p2))
         (if (< old 1e-9)
           (princ "\nHai diem trung nhau, khong scale duoc.")
           (progn
             (if (not (equal (caddr p1) (caddr p2) 1e-6))
               (princ "\nLuu y: hai diem lech cao do Z, dang dung khoang cach 3D."))
             (initget 7)
             (setq new (getdist (strcat "\nKich thuoc hien tai = " (rtos old)
                                        ". Nhap kich thuoc dung: ")))
             (command "_.SCALE" ss "" "_non" p1 (/ new old))
             (vsgn:finish-command)
             (princ (strcat "\nDa scale " (itoa (sslength ss)) " doi tuong: "
                            (rtos old) " -> " (rtos new)
                            " (he so " (rtos (/ new old) 2 8) ")"))))))))
  (setvar "CMDECHO" echo)
  (vla-EndUndoMark doc)
  (princ))

(princ "\nVsgn.CAD da load. Lenh: DONVI, SC2P")
(princ)
