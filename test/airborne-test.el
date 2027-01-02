;;; airborne-test.el --- Tests for airborne  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Michelangelo Rodriguez
;; SPDX-License-Identifier: GPL-3.0-or-later

;;; Commentary:

;; Run them with "make test", in an isolated Emacs with a temporary HOME.
;; A shell script stands for the game, which is never started.

;;; Code:

(require 'ert)
(require 'cl-lib)
(require 'airborne)

(defconst airborne-test--english "# a330 — en

## Toujours disponible

- shift+alt+C — reads the checklist item again
- Escape — pauses the flight
- PageUp — opens the throttle
- shift+semicolon — reads the last chat message

## Contrôle majuscule plus un chiffre

### ctrl+1 — Flight controls

- F — reads the flaps
- shift+F — extends the flaps

### ctrl+maj+4 — Air conditioning

- shift+K — Left landing light, on

### ctrl+maj+7 — Fuel

- Q — reads Left tank pump 1
- ctrl+Q — Left tank pump 1, off
- (PUMP 1 : off, on)

### ctrl+maj+8 — Lights

- shift+K — Left landing light, on
- ctrl+K — Left landing light, off
- shift+L — Right landing light, on

## Altro

- F2 — opens the cabin handset
")

(defconst airborne-test--italian "# a330 — it

## Toujours disponible

- Shift+alt+C — legge di nuovo l'elemento della checklist
- Escape — mette il volo in pausa
- Pagina Su — apre la manetta
- Shift+punto e virgola — legge l'ultimo messaggio di chat

## Contrôle majuscule plus un chiffre

### ctrl+1 — Comandi di volo

- F — legge la posizione dei flap
- Shift+F — estende i flap

### ctrl+maj+4 — Aria condizionata

- Shift+K — Luce di atterraggio sinistra, acceso

### ctrl+maj+7 — Carburante

- Q — legge Pompa serbatoio sinistro 1
- control+Q — Pompa serbatoio sinistro 1, spento
- (PUMP 1 : spento, acceso)

### ctrl+maj+8 — Luci

- Shift+K — Luce di atterraggio sinistra, acceso
- control+K — Luce di atterraggio sinistra, spento
- Shift+L — Luce di atterraggio destra, acceso

## Altro

- F2 — apre l'interfono di cabina
")

(defmacro airborne-test--with-game (outputs &rest body)
  "Run BODY with a false game that prints OUTPUTS and logs its arguments.
OUTPUTS is an alist (LANGUAGE . TEXT), and its first language is the one
in use.  In BODY, `calls' returns the list of the logged command lines, and
`store' writes a file of the directory of the translations."
  (declare (indent 1))
  `(let* ((dir (make-temp-file "airborne" t))
          (outputs ,outputs)
          (airborne-program (expand-file-name "game" dir))
          (airborne-settings-file (expand-file-name "settings.json" dir))
          (airborne-translations-directory (file-name-as-directory dir))
          (airborne-language (caar outputs))
          (airborne-key-names nil)
          (airborne-keyboard "us")
          (log (expand-file-name "log" dir))
          (airborne--cache nil)
          (coding-system-for-write 'utf-8-unix))
     (cl-flet ((calls () (and (file-exists-p log)
                              (with-temp-buffer
                                (insert-file-contents log)
                                (split-string (buffer-string) "\n" t))))
               (store (name text)
                 (write-region text nil (expand-file-name name dir) nil 0)))
       (ignore #'calls #'store)
       (unwind-protect
           (progn
             (pcase-dolist (`(,language . ,text) outputs)
               (store (concat "out-" language) text))
             (store "game"
                    (format "#!/bin/sh\necho \"$*\" >> %s\ncat %s/out-$4\n"
                            log dir))
             (set-file-modes airborne-program #o755)
             (store "settings.json" "{\"Aircraft\": \"Airbus A330-200\"}")
             ,@body)
         (dolist (name '("*AirBorne keys*" "*AirBorne guide*"
                         "*AirBorne checklist*" "*AirBorne flight*"))
           (when (get-buffer name)
             (kill-buffer name)))
         (delete-directory dir t)))))

(defconst airborne-test--both
  `(("it" . ,airborne-test--italian) ("en" . ,airborne-test--english))
  "Outputs of a game in Italian.")

(defconst airborne-test--only-english `(("en" . ,airborne-test--english))
  "Outputs of a game in English.")

(defun airborne-test--lines (language &optional query)
  "Return the lines of the false game in LANGUAGE for QUERY."
  (mapcar #'airborne--entry-line
          (airborne--search (or query "") (airborne--entries "A330" language)
                            language)))

;;;; The language

(defconst airborne-test--languages "{\"languages\": [
 {\"tag\": \"de\", \"name\": \"German\", \"approved\": 0},
 {\"tag\": \"it\", \"name\": \"Italian\", \"approved\": 9496},
 {\"tag\": \"nl\", \"name\": \"dutch\", \"approved\": 12}]}"
  "Languages of the false game.")

(ert-deftest airborne-test-supported-languages ()
  "The languages come from the game, only if they have translations."
  (airborne-test--with-game airborne-test--both
    (should (equal (airborne--supported-languages)
                   (cons '("en" . "English") airborne--languages)))
    (store "languages.json" airborne-test--languages)
    (should (equal (airborne--supported-languages)
                   '(("en" . "English") ("it" . "Italian") ("nl" . "Dutch"))))
    (dolist (bad '("" "[]" "{}" "{\"languages\": [{}]}"))
      (store "languages.json" bad)
      (should (assoc "it" (airborne--supported-languages))))))

(ert-deftest airborne-test-language ()
  "The language is the one of the variable, of the system, or English."
  (airborne-test--with-game airborne-test--both
    (store "languages.json" airborne-test--languages)
    (dolist (case '((("it") . "it") (("it_IT.UTF-8") . "it") (("IT") . "it")
                    (("de") . "en") (("xx") . "en") (("") . "en")
                    ;; The system: LC_ALL, LC_MESSAGES, LANG, LANGUAGE.
                    ((locale nil nil "it_IT.UTF-8") . "it")
                    (("locale" nil nil "it_IT.UTF-8") . "it")
                    ((locale nil "nl_NL" "it_IT.UTF-8") . "nl")
                    ((locale "it_IT" "nl_NL" "en_US") . "it")
                    ((locale "" "" "it") . "it")
                    ((locale nil nil "de_DE.UTF-8") . "en")
                    ((locale nil nil "de_DE.UTF-8" "de:it:en") . "it")
                    ((locale nil nil "it_IT.UTF-8" "en") . "en")
                    ((locale nil nil "C.UTF-8" "it") . "en")
                    ((locale nil nil "POSIX" "it") . "en")
                    ((locale) . "en")))
      (pcase-let* ((`(,airborne-language ,all ,messages ,lang ,language)
                    (car case))
                   (process-environment
                    (cl-loop for (name . value)
                             in `(("LC_ALL" . ,all) ("LC_MESSAGES" . ,messages)
                                  ("LANG" . ,lang) ("LANGUAGE" . ,language))
                             collect (if value (concat name "=" value) name))))
        (should (equal case (cons (car case) (airborne--language))))))))

(ert-deftest airborne-test-set-language ()
  "The command offers the languages of the game, and saves the choice."
  (airborne-test--with-game airborne-test--both
    (store "languages.json" airborne-test--languages)
    (let ((custom-file (expand-file-name "custom.el" dir))
          ;; Otherwise Emacs refuses to save, as after "emacs -q".
          (user-init-file (expand-file-name "init.el" dir))
          (process-environment (append '("LC_ALL=it_IT.UTF-8" "LANGUAGE=")
                                       process-environment))
          offered answer)
      (cl-letf (((symbol-function 'completing-read)
                 (lambda (_prompt choices &rest _)
                   (setq offered (mapcar #'car choices))
                   answer))
                ((get 'airborne-language 'saved-value) nil))
        (cl-flet ((saved ()
                    (with-temp-buffer
                      (insert-file-contents custom-file)
                      (and (re-search-forward
                            "'(airborne-language \\(.+?\\))" nil t)
                           (match-string 1)))))
          (setq answer "Dutch (nl)")
          (call-interactively #'airborne-set-language)
          (should (equal offered '("locale (language of the system: Italian)"
                                   "English (en)" "Italian (it)" "Dutch (nl)")))
          (should (equal airborne-language "nl"))
          (should (equal (saved) "\"nl\""))
          (setq answer "locale (language of the system: Italian)")
          (call-interactively #'airborne-set-language)
          (should (eq airborne-language 'locale))
          (should-not (equal (saved) "\"nl\""))
          (should-error (airborne-set-language "de") :type 'user-error)
          (let ((user-init-file nil))
            (should (string-suffix-p ", not saved"
                                     (airborne-set-language 'locale))))
          (should (eq airborne-language 'locale)))))))

;;;; The keys

(ert-deftest airborne-test-lines ()
  "Every line has the whole sequence, and panels end with their section."
  (airborne-test--with-game airborne-test--both
    (should (equal (airborne-test--lines "it")
                   '("Legge di nuovo l'elemento della checklist: Maiusc+Alt+C."
                     "Mette il volo in pausa: Esc."
                     "Apre la manetta: Pagina Su."
                     "Legge l'ultimo messaggio di chat: Maiusc+punto e virgola."
                     "Legge la posizione dei flap: Ctrl+1, poi F. Comandi di volo."
                     "Estende i flap: Ctrl+1, poi Maiusc+F. Comandi di volo."
                     "Luce di atterraggio sinistra, acceso: Ctrl+Maiusc+4, poi Maiusc+K. Aria condizionata."
                     "Legge Pompa serbatoio sinistro 1: Ctrl+Maiusc+7, poi Q. Carburante."
                     "Pompa serbatoio sinistro 1, spento: Ctrl+Maiusc+7, poi Ctrl+Q. Carburante."
                     "Luce di atterraggio sinistra, acceso: Ctrl+Maiusc+8, poi Maiusc+K. Luci."
                     "Luce di atterraggio sinistra, spento: Ctrl+Maiusc+8, poi Ctrl+K. Luci."
                     "Luce di atterraggio destra, acceso: Ctrl+Maiusc+8, poi Maiusc+L. Luci."
                     "Apre l'interfono di cabina: F2.")))
    (should (equal (seq-take (airborne-test--lines "en") 6)
                   '("Reads the checklist item again: Shift+Alt+C."
                     "Pauses the flight: Esc."
                     "Opens the throttle: Page Up."
                     "Reads the last chat message: Shift+semicolon."
                     "Reads the flaps: Ctrl+1, then F. Flight controls."
                     "Extends the flaps: Ctrl+1, then Shift+F. Flight controls.")))))

(ert-deftest airborne-test-key-names ()
  "The user can change the names of the keys, also after reading them."
  (airborne-test--with-game airborne-test--both
    (airborne--entries "A330" "it")
    (setq airborne-key-names '(("Semicolon" . "ò") ("shift" . "Shift")))
    (should (equal (airborne-test--lines "it" "ultimo")
                   '("Legge l'ultimo messaggio di chat: Shift+ò.")))
    (should (equal (airborne-test--lines "en" "last")
                   '("Reads the last chat message: Shift+ò.")))))

(ert-deftest airborne-test-keyboard ()
  "The keyboard is the one of the variable, of the country, or American."
  (dolist (case '((("it" "en_US.UTF-8") . "it") ((locale "it_IT.UTF-8") . "it")
                  ((locale "it_CH.UTF-8") . "us") ((locale "de_AT@euro") . "de")
                  ((locale nil) . "us") (("xx" "it_IT") . "us")))
    (pcase-let* ((`(,airborne-keyboard ,locale) (car case))
                 (process-environment
                  (list (if locale (concat "LC_ALL=" locale) "LC_ALL")
                        "LC_MESSAGES" "LANG")))
      (should (equal case (cons (car case) (car (airborne--keyboard)))))))
  (dolist (keyboard airborne--keyboards)
    (should (length= (nth 1 keyboard) 10)))
  (airborne-test--with-game airborne-test--both
    (airborne--entries "A330" "it")
    (setq airborne-keyboard "it")
    (should (equal (airborne-test--lines "it" "ultimo")
                   '("Legge l'ultimo messaggio di chat: Maiusc+ò.")))))

(ert-deftest airborne-test-event-key ()
  "Every event has the name of the key in its place on the keyboard."
  (dolist (case '(("us" "f" . "f") ("us" "F" . "shift+f") ("us" "C-f" . "ctrl+f")
                  ("us" "C-S-f" . "ctrl+shift+f") ("us" "M-N" . "alt+shift+n")
                  ("us" "C-7" . "ctrl+7") ("us" "C-&" . "ctrl+shift+7")
                  ("it" "C-/" . "ctrl+shift+7") ("us" "C-/" . "ctrl+/")
                  ("it" "C-S-7" . "ctrl+shift+7") ("it" "=" . "shift+0")
                  ("us" ")" . "shift+0") ("it" ")" . "shift+9")
                  ("it" "M-!" . "alt+shift+1") ("it" "ò" . "semicolon")
                  ("it" "ç" . "shift+semicolon") ("it" ";" . "shift+comma")
                  ("us" ";" . "semicolon") ("us" ":" . "shift+semicolon")
                  ("es" "Ñ" . "shift+semicolon") ("us" "," . "comma")
                  ("us" "<tab>" . "tab") ("us" "C-i" . "ctrl+i")
                  ("us" "<backtab>" . "shift+tab") ("us" "S-<return>" . "shift+enter")
                  ("us" "C-m" . "ctrl+m") ("it" "C-@" . "ctrl+space")
                  ("us" "C-@" . "ctrl+shift+2")
                  ("us" "C-SPC" . "ctrl+space") ("us" "SPC" . "space")
                  ("us" "S-<prior>" . "shift+pageup") ("us" "C-g" . "ctrl+g")
                  ("us" "C-S-<f7>" . "ctrl+shift+f7") ("us" "<escape>" . "escape")
                  ("us" "<insert>")))
    (let ((airborne-keyboard (car case)))
      (should (equal case
                     `(,(car case) ,(cadr case)
                       . ,(airborne--event-key (aref (kbd (cadr case)) 0))))))))

(ert-deftest airborne-test-french-keys ()
  "The panels use the name that the language gives to the shift key."
  (airborne-test--with-game
      '(("fr" . "- maj+Bas — pique\n### ctrl+maj+7 — Carburant\n- Q — lit\n")
        ("en" . "- shift+Up — dives\n### ctrl+maj+7 — Fuel\n- Q — reads\n"))
    (should (equal (airborne-test--lines "fr")
                   '("Pique: Maj+Bas."
                     "Lit: Ctrl+Maj+7, then Q. Carburant.")))))

(ert-deftest airborne-test-not-aligned ()
  "A list that does not match the English one is not used."
  (dolist (other '("- F1 — apre\n" "- F1 — apre\n- F2 — chiude\n- F3 — x\n"
                   "- F1 — apre\n### ctrl+1 — P\n- F2 — chiude\n"))
    (airborne-test--with-game
        `(("it" . ,other) ("en" . "- F1 — opens\n- F2 — closes\n"))
      (should (equal (airborne-test--lines "it")
                     '("Opens: F1." "Closes: F2."))))))

(ert-deftest airborne-test-display ()
  "The keys of the display are added where the game lists only its name."
  (dolist (case '(("MCDU" "MCDU" "MCDU")
                  ("M F D" "MFD, the MCDU" "MFD, cioè MCDU")))
    (airborne-test--with-game
        `(("it" . ,(format "- Su — abbassa\n### ctrl+8 — %s\n\n\n### ctrl+9 — Incendio\n\n- Q — legge\n" (car case)))
          ("en" . ,(format "- Up — lowers\n### ctrl+8 — %s\n\n\n### ctrl+9 — Fire\n\n- Q — reads\n" (car case))))
      (let ((lines (airborne-test--lines "it")))
        (should (length= lines (+ 2 (length airborne--display-keys))))
        (should (equal (nth 1 lines)
                       (format "Va alla riga precedente: Ctrl+8, poi Su. %s."
                               (nth 2 case))))
        (should (equal (car (last lines))
                       "Legge: Ctrl+9, poi Q. Incendio.")))
      (should (equal (airborne-test--lines "it" "mcdu fase avvicinamento")
                     (list (format "Attiva la fase di avvicinamento: Ctrl+8, poi Ctrl+P, poi F8, poi F8. %s."
                                   (nth 2 case)))))
      (should (equal (airborne-test--lines "en" "line 6 key")
                     (mapcar (lambda (row)
                               (format "Presses the %s. %s." row (nth 1 case)))
                             '("left key of line 6: Ctrl+8, then F8"
                               "right key of line 6: Ctrl+8, then Shift+F8")))))))

(ert-deftest airborne-test-display-listed ()
  "The keys of the display that the game lists replace ours."
  (airborne-test--with-game '(("en" . "### ctrl+8 — MCDU\n\n- F9 — reads\n"))
    (should (equal (airborne-test--lines "en")
                   '("Reads: Ctrl+8, then F9. MCDU.")))))

(ert-deftest airborne-test-search ()
  "Words match in any order, by their beginning, whatever their ending."
  (airborne-test--with-game airborne-test--both
    (dolist (case '(("it" "spento pompa" . 1) ("it" "POMPE spente" . 1)
                    ("it" "luci atterraggio" . 4) ("it" "elemento" . 1)
                    ("it" "carburante" . 2) ("it" "ctrl+q" . 1)
                    ("it" "f2" . 1) ("it" "ompa" . 0) ("it" "pompa luci" . 0)
                    ("en" "pumps" . 2) ("en" "lights landing off" . 1)
                    ("en" "pumpe" . 0)
                    ;; Without spaces, a word can begin anywhere.
                    ("zh" "ump" . 2)))
      (should (equal case
                     `(,(car case) ,(cadr case)
                       . ,(length (airborne--search
                                   (cadr case)
                                   (airborne--entries
                                    "A330" (if (equal (car case) "it")
                                               "it" "en"))
                                   (car case)))))))))

(ert-deftest airborne-test-command ()
  "The command lists the results, and RET copies the sequence."
  (airborne-test--with-game airborne-test--both
    (save-window-excursion
      (airborne-keys "pompa spento")
      (should (equal (buffer-string)
                     "Pompa serbatoio sinistro 1, spento: Ctrl+Maiusc+7, poi Ctrl+Q. Carburante.\n"))
      (should buffer-read-only)
      (let (kill-ring interprogram-cut-function)
        (call-interactively (key-binding (kbd "RET")))
        (should (equal (car kill-ring) "Ctrl+Maiusc+7, poi Ctrl+Q")))
      (should (equal (calls) '("keys Airbus A330-200 --lang en"
                               "keys Airbus A330-200 --lang it"))))))

(ert-deftest airborne-test-cache ()
  "The game is asked again only for another aircraft, language or version."
  (airborne-test--with-game airborne-test--only-english
    (store "out-it" airborne-test--italian)
    (airborne--entries "A330" "en")
    (airborne--entries "A330" "en")
    (should (length= (calls) 1))
    (airborne--entries "A320" "en")
    (should (length= (calls) 2))
    (set-file-times airborne-program '(20000 0))
    (airborne--entries "A320" "en")
    (should (length= (calls) 3))
    (airborne--entries "A320" "it")
    (should (length= (calls) 5))))

(ert-deftest airborne-test-reload ()
  "Loading the module again forgets the keys already read."
  (let ((airborne--cache '(old)))
    (load "airborne" nil t)
    (should-not airborne--cache))
  (let ((airborne--airports-cache '(old)))
    (load "airborne" nil t)
    (should-not airborne--airports-cache)))

(ert-deftest airborne-test-search-again ()
  "Searching from the list keeps the aircraft of the list."
  (airborne-test--with-game airborne-test--only-english
    (save-window-excursion
      (airborne-keys "pump" "A350")
      (airborne-search-again "handset")
      (should (equal airborne--aircraft "A350"))
      (should (equal (buffer-string) "Opens the cabin handset: F2.\n")))))

(ert-deftest airborne-test-guide ()
  "The guide is a folded, read-only Org buffer, also the second time."
  (airborne-test--with-game airborne-test--both
    (save-window-excursion
      (dotimes (_ 2)
        (airborne-guide "A350")
        (should (derived-mode-p 'org-mode))
        (should buffer-read-only)
        (should-error (insert "x") :type 'buffer-read-only)
        (should-not (buffer-file-name))
        (should (equal airborne--aircraft "A350"))
        (should (string-prefix-p "* Senza pannello
- Legge di nuovo l'elemento della checklist: Maiusc+Alt+C.
- Mette il volo in pausa: Esc.
- Apre la manetta: Pagina Su.
- Legge l'ultimo messaggio di chat: Maiusc+punto e virgola.
- Apre l'interfono di cabina: F2.
* Comandi di volo: Ctrl+1
- Legge la posizione dei flap: Ctrl+1, poi F.
" (buffer-substring-no-properties (point-min) (point-max)))))
      (search-forward "sinistro 1, spento")
      (should (invisible-p (point)))
      (goto-char (point-min))
      (search-forward "* Carburante")
      (should-not (invisible-p (point)))
      (call-interactively (key-binding (kbd "TAB")))
      (search-forward "sinistro 1, spento")
      (should-not (invisible-p (point)))
      (let (kill-ring interprogram-cut-function)
        (call-interactively (key-binding (kbd "RET")))
        (should (equal (car kill-ring) "Ctrl+Maiusc+7, poi Ctrl+Q")))
      (should (eq (key-binding "s") #'airborne-search-again))
      (should (eq (key-binding "q") #'quit-window))
      (setq airborne-language "en")
      (airborne-guide "A350")
      (should (looking-at-p "\\* Without panel$")))))

;;;; What a key does

(defmacro airborne-test--typing (keys &rest body)
  "Run BODY while the user types KEYS, and return the last message.
`prompts' is the list of the prompts, the last one first."
  (declare (indent 1))
  `(let ((typed (append (kbd ,keys) nil))
         prompts said)
     (cl-letf (((symbol-function 'display-graphic-p) #'always)
               ((symbol-function 'read-event)
                (lambda (&optional prompt &rest _)
                  (push prompt prompts)
                  (pop typed)))
               ((symbol-function 'message)
                (lambda (format &rest arguments)
                  (setq said (apply #'format format arguments)))))
       ,@body
       (should-not typed)
       (ignore prompts)
       said)))

(ert-deftest airborne-test-describe-key ()
  "A key tells what it does, alone or in its panel."
  (airborne-test--with-game airborne-test--both
    (setq airborne-keyboard "it")
    (dolist (case '(("<f2>" . "Apre l'interfono di cabina: F2.")
                    ("M-C" . "Legge di nuovo l'elemento della checklist: Maiusc+Alt+C.")
                    ("ç" . "Legge l'ultimo messaggio di chat: Maiusc+ò.")
                    ("C-1 F" . "Estende i flap: Ctrl+1, poi Maiusc+F. Comandi di volo.")
                    ("C-/ C-q" . "Pompa serbatoio sinistro 1, spento: Ctrl+Maiusc+7, poi Ctrl+Q. Carburante.")
                    ;; Another panel replaces the first one.
                    ("C-1 C-/ q" . "Legge Pompa serbatoio sinistro 1: Ctrl+Maiusc+7, poi Q. Carburante.")
                    ("C-1 <f2>" . "Apre l'interfono di cabina: F2. This key does not depend on the panel.")))
      (should (equal case (cons (car case)
                                (airborne-test--typing (car case)
                                  (airborne-describe-key))))))
    (airborne-test--typing "C-1 f"
      (airborne-describe-key)
      (should (equal prompts
                     '("Ctrl+1, Comandi di volo. Key, or C-h for the list: "
                       "Key of Airbus A330-200: "))))
    (dolist (keys '("z" "C-1 z" "C-h" "<insert>"))
      (airborne-test--typing keys
        (should-error (airborne-describe-key) :type 'user-error)))
    (dolist (keys '("C-g" "C-1 C-g"))
      (airborne-test--typing keys
        (should (eq (condition-case nil (airborne-describe-key) (quit 'quit))
                    'quit))))))

(ert-deftest airborne-test-describe-panel ()
  "C-h lists the keys of the panel, and k describes another key."
  (airborne-test--with-game airborne-test--both
    (save-window-excursion
      (should (equal (airborne-test--typing "C-& C-h"
                       (airborne-describe-key "A350"))
                     "2 keys. Legge Pompa serbatoio sinistro 1: Ctrl+Maiusc+7, poi Q. Carburante."))
      (should (equal (buffer-string) "Legge Pompa serbatoio sinistro 1: Ctrl+Maiusc+7, poi Q. Carburante.
Pompa serbatoio sinistro 1, spento: Ctrl+Maiusc+7, poi Ctrl+Q. Carburante.
"))
      (should (eq (key-binding "k") #'airborne-describe-key))
      ;; It keeps the aircraft of the list.
      (airborne-test--typing "<f2>"
        (call-interactively #'airborne-describe-key)
        (should (equal prompts '("Key of A350: ")))))))

(ert-deftest airborne-test-describe-used-quit-and-help ()
  "C-g is described where the game uses it, and C-h lists it."
  (airborne-test--with-game
      '(("en" . "### ctrl+1 — P\n- ctrl+G — lowers\n- ctrl+H — turns\n"))
    (should (equal (airborne-test--typing "C-1 C-g" (airborne-describe-key))
                   "Lowers: Ctrl+1, then Ctrl+G. P."))
    (save-window-excursion
      (airborne-test--typing "C-1 C-h" (airborne-describe-key))
      (should (string-search "Turns: Ctrl+1, then Ctrl+H. P." (buffer-string))))))

(ert-deftest airborne-test-describe-display ()
  "The keys of the display are described, and the others are typed on it."
  (airborne-test--with-game
      '(("en" . "- 1 — reads\n- F1 — opens\n### ctrl+8 — MCDU\n\n"))
    (dolist (case '(("C-8 C-p" . "Opens the performance page: Ctrl+8, then Ctrl+P. MCDU.")
                    ("C-8 1" . "Types a character on the display")
                    ("C-8 A" . "Types a character on the display")
                    ("C-8 <f1>" . "Opens: F1. This key does not depend on the panel.")))
      (should (equal case (cons (car case)
                                (airborne-test--typing (car case)
                                  (airborne-describe-key))))))))

(ert-deftest airborne-test-read-event ()
  "The mouse is ignored, and a terminal prefers the named keys."
  (dolist (case '((t ((switch-frame nil) ?a) . ?a) (t (?\t) . ?\t)
                  (nil (?\t) . tab) (nil (?\d) . backspace) (nil (?a) . ?a)))
    (let* ((events (cadr case))
           (read (lambda (&rest _) (pop events))))
      (cl-letf (((symbol-function 'display-graphic-p) (lambda (&rest _) (car case)))
                ((symbol-function 'read-event) read)
                ((symbol-function 'read-key) read))
        (should (equal (airborne--read-event "") (cddr case)))))))

;;;; The checklists

(ert-deftest airborne-test-item-keys ()
  "The keys of an item name each panel once, with what they do."
  (airborne-test--with-game airborne-test--both
    (dolist (case '((("x" ("reads" . "reads the flaps")
                      ("extends" . "extends the flaps"))
                     "Ctrl+1, then F reads, Shift+F extends"
                     "Ctrl+1, poi F legge, Maiusc+F estende")
                    (("x" ("turns on" . "Right landing light, on")
                      ("turns off" . ".* landing light, off"))
                     "Ctrl+Shift+8, then Shift+L turns on, Ctrl+K turns off"
                     "Ctrl+Maiusc+8, poi Maiusc+L accende, Ctrl+K spegne")
                    (("x" ("turns on" . ".* landing light, on"))
                     "Ctrl+Shift+4, then Shift+K turns on"
                     "Ctrl+Maiusc+4, poi Maiusc+K accende")
                    (("x" ("extends" . "extends the flaps")
                      ("calls" . "opens the cabin.*"))
                     "Ctrl+1, then Shift+F extends; F2 calls"
                     "Ctrl+1, poi Maiusc+F estende; F2 chiama")
                    (("x" ("calls" . "opens the cabin.*")
                      ("extends" . "extends the flaps"))
                     "F2 calls; Ctrl+1, then Shift+F extends"
                     "F2 chiama; Ctrl+1, poi Maiusc+F estende")
                    ;; Only whole actions match.
                    (("x" ("reads" . "the flaps")) nil nil)))
      (should (equal case
                     (cons (car case)
                           (mapcar (lambda (language)
                                     (airborne--item-keys
                                      (car case)
                                      (airborne--entries "A330" language)
                                      language))
                                   '("en" "it"))))))))

(ert-deftest airborne-test-checklist ()
  "The list has every item, and SPC goes to the next one not done."
  (airborne-test--with-game airborne-test--both
    (save-window-excursion
      (let ((airborne--checklists
             '(("4. After take-off"
                ("Flaps retracted" ("extends" . "extends the flaps"))
                ("Weather radar on" ("turns on" . "radar"))
                ("Cabin ready" ("calls" . "opens the cabin.*")))
               ("5. Before landing"
                ("Cabin ready" ("calls" . "opens the cabin.*")))))
            kill-ring interprogram-cut-function)
        (airborne-checklist "4. After take-off" "A350")
        (should buffer-read-only)
        (should (equal (buffer-string) "Flap rientrati: Ctrl+1, poi Maiusc+F estende.
Radar meteorologico acceso: tasti non trovati per questo aereo.
Cabina pronta: F2 chiama.
"))
        (forward-line 1)
        (should-error (airborne-copy-keys) :type 'user-error)
        (call-interactively (key-binding (kbd "SPC")))
        (should (looking-at-p "Cabina"))
        (call-interactively (key-binding (kbd "SPC")))
        ;; The first line was skipped.
        (should (looking-at-p "Flap"))
        ;; The marks do not depend on the current language.
        (setq airborne-language "en")
        (call-interactively (key-binding (kbd "SPC")))
        (should (equal (buffer-string) "Fatto. Flap rientrati: Ctrl+1, poi Maiusc+F estende.
Fatto. Radar meteorologico acceso: tasti non trovati per questo aereo.
Fatto. Cabina pronta: F2 chiama.
"))
        (goto-char (point-min))
        (call-interactively (key-binding (kbd "RET")))
        (should (equal (car kill-ring) "Ctrl+1, poi Maiusc+F estende"))
        (call-interactively (key-binding (kbd "SPC")))
        (should (looking-at-p "Flap"))
        (call-interactively (key-binding (kbd "SPC")))
        (should (looking-at-p "Fatto\\. Flap"))
        (goto-char (point-max))
        (should-error (airborne-checklist-done) :type 'user-error)
        (airborne-checklist-change "5. Before landing")
        (should (equal airborne--aircraft "A350"))
        (should (equal (buffer-string) "Cabin ready: F2 calls.\n"))
        (should-error (airborne-checklist "3") :type 'user-error)))))

(ert-deftest airborne-test-read-phase ()
  "The phases are offered in the language in use."
  (airborne-test--with-game airborne-test--both
    (cl-letf (((symbol-function 'completing-read)
               (lambda (_prompt choices &rest _) (car (nth 4 choices)))))
      (dolist (airborne-language '("it" "en" "fr"))
        (should (equal (airborne--read-phase) "5. Before landing"))))
    (should (equal (airborne--text "5. Before landing" "it")
                   "5. Prima dell'atterraggio"))
    (should (equal (airborne--text "5. Before landing" "fr")
                   "5. Before landing"))))

(ert-deftest airborne-test-texts ()
  "Every translation has all the texts of this module, once, and no others."
  (let ((texts (list ", then " "Without panel" "Done" "MFD, the MCDU"
                     "keys not found for this aircraft"
                     "Departure: %s. %s." "Destination: %s. %s."
                     " You have never landed there."
                     "Runway with ILS: %d metres."
                     "Distance: %d kilometres, about %d h %02d min, with %s.")))
    (dolist (row airborne--display-keys)
      (push (cadr row) texts))
    (pcase-dolist (`(,phase . ,items) airborne--checklists)
      (push phase texts)
      (pcase-dolist (`(,item . ,steps) items)
        (push item texts)
        (dolist (step steps)
          (push (car step) texts))))
    (pcase-dolist (`(,_language . ,translations) airborne--texts)
      (should (equal (sort (mapcar #'car translations) #'string<)
                     (sort (seq-uniq texts) #'string<))))))

;;;; A random flight

(defun airborne-test--airports (rows)
  "Return a file of airports with ROWS.
Each row is (CODE NAME TYPE LATITUDE LONGITUDE ELEVATION COUNTRY CITY AIRLINE),
where LATITUDE and LONGITUDE are lists of four bytes."
  (cl-flet ((text (string)
              (let ((bytes (encode-coding-string string 'utf-8)))
                (concat (unibyte-string (length bytes)) bytes))))
    (apply
     #'concat "AIRBAPT\0\2\0\0\0" (unibyte-string (length rows) 0 0 0)
     (mapcar
      (pcase-lambda (`(,code ,name ,type ,latitude ,longitude ,elevation
                             ,country ,city ,airline))
        (concat (text code) (text name) (unibyte-string type)
                (apply #'unibyte-string latitude)
                (apply #'unibyte-string longitude)
                (if elevation (unibyte-string 1 0 0 0 0) (unibyte-string 0))
                (text country) (text city) (unibyte-string airline)
                (text "")))
      rows))))

(defconst airborne-test--world
  ;; 0, 10, 20 and 40 degrees, and -10.
  (let ((zero '(0 0 0 0)) (ten '(0 0 #x20 #x41)) (twenty '(0 0 #xa0 #x41))
        (forty '(0 0 #x20 #x42)) (minus '(0 0 #x20 #xc1)))
    `(("AAAA" "Alfa Airport" 2 ,zero ,zero t "AA" "Alfa" 1)
      ("BBBB" "Città Airport" 2 ,zero ,ten nil "BB" "Beta" 1)
      ("CCCC" "Charlie Airport" 2 ,zero ,minus t "CC" "Charlie" 1)
      ("DDDD" "Delta Airport" 2 ,zero ,forty t "DD" "Delta" 1)
      ;; Small, without airline flights, and without an ICAO code.
      ("EEEE" "Echo Airport" 1 ,zero ,ten t "EE" "Echo" 1)
      ("FFFF" "Fox Airport" 2 ,zero ,ten t "FF" "Fox" 0)
      ("G-1" "Golf Airport" 2 ,zero ,twenty t "GG" "Golf" 1)))
  "Airports of the false game, all on the equator.")

(defun airborne-test--runway (metres &optional width surface no-ils)
  "Return what the game prints for an airport with a runway of METRES.
WIDTH is 45 metres and SURFACE is asphalt by default.  NO-ILS removes the
ILS."
  (format "9 aerodromes, 9 runways

XXXX  Name
  Tower     118.700
  Large, City, XX, 4 m
  09/27  %d × %d m, %s, lit
    09   threshold 0.0, 0.0  course 090%s
    27   threshold 0.0, 0.0  course 270
" metres (or width 45) (or surface "ASP")
          (if no-ils "" "  ILS 108.65 IXX 3.0°")))

(defun airborne-test--outputs (runways)
  "Return what the false game prints for each airport, as (CODE . OUTPUT).
RUNWAYS is as in `airborne-test--with-world'."
  (mapcar (lambda (row)
            (or (assoc (car row) runways)
                (cons (car row) (airborne-test--runway 4000))))
          airborne-test--world))

(defmacro airborne-test--with-world (runways &rest body)
  "Run BODY with the false game and `airborne-test--world'.
RUNWAYS is an alist (CODE . OUTPUT); the others have a runway of 4000 metres."
  (declare (indent 1))
  `(airborne-test--with-game airborne-test--both
     (let ((airborne-airports-file (expand-file-name "airports" dir))
           (airborne-logbook-file (expand-file-name "logbook.json" dir))
           (airborne--airports-cache nil))
       (let ((coding-system-for-write 'no-conversion))
         (store "airports" (airborne-test--airports airborne-test--world)))
       (pcase-dolist (`(,code . ,output) (airborne-test--outputs ,runways))
         (store (concat "out-" code) output))
       ,@body)))

(defun airborne-test--destinations (duration &optional aircraft)
  "Return the destinations drawn from AAAA in many flights of DURATION."
  (let ((from (car (airborne--airports))))
    (sort (seq-uniq
           (cl-loop repeat 25
                    for flight = (airborne--draw-flight
                                  (or aircraft "Airbus A330-200") duration from)
                    when flight collect (plist-get (plist-get flight :to) :code)))
          #'string<)))

(ert-deftest airborne-test-airports ()
  "Only the large airports with airline flights and an ICAO code are read."
  (airborne-test--with-world nil
    (should (equal (mapcar (lambda (airport)
                             (list (plist-get airport :code)
                                   (plist-get airport :name)
                                   (plist-get airport :latitude)
                                   (plist-get airport :longitude)))
                           (airborne--airports))
                   '(("AAAA" "Alfa Airport" 0.0 0.0)
                     ("BBBB" "Città Airport" 0.0 10.0)
                     ("CCCC" "Charlie Airport" 0.0 -10.0)
                     ("DDDD" "Delta Airport" 0.0 40.0))))
    (should (< 1111 (apply #'airborne--distance
                           (seq-take (airborne--airports) 2))
               1113))))

(ert-deftest airborne-test-airports-unknown-format ()
  "A file in another format is refused, and never gives false airports."
  (airborne-test--with-world nil
    (let* ((good (airborne-test--airports airborne-test--world))
           (coding-system-for-write 'no-conversion)
           (version (copy-sequence good)))
      (aset version 8 3)
      (dolist (bad (list "" "x" version (substring good 0 -20)
                         ;; A longer record: the next ones are out of place.
                         (concat (substring good 0 40) "xx" (substring good 40))
                         (airborne-test--airports nil)))
        (store "airports" bad)
        (setq airborne--airports-cache nil)
        (should-error (airborne--airports) :type 'user-error)
        (should-not airborne--airports-cache))
      (delete-file airborne-airports-file)
      (should-error (airborne--airports) :type 'user-error))))

(ert-deftest airborne-test-airports-cache ()
  "The airports are read again only when the file changes."
  (airborne-test--with-world nil
    (let ((airports (airborne--airports)))
      (should (eq airports (airborne--airports)))
      (set-file-times airborne-airports-file '(20000 0))
      (should-not (eq airports (airborne--airports))))))

(ert-deftest airborne-test-longest-runway ()
  "A runway counts if it is paved, wide enough and, if needed, with an ILS."
  (dolist (case `((,(airborne-test--runway 3000) 3000 3000)
                  (,(airborne-test--runway 3000 45 "Concrete") 3000 3000)
                  (,(airborne-test--runway 3000 30) 0 0)
                  (,(airborne-test--runway 3000 45 "GRS") 0 0)
                  (,(airborne-test--runway 3000 45 "ASP" t) 3000 0)
                  ;; The longest one has no ILS.
                  (,(concat (airborne-test--runway 3000)
                            "  10/28  3500 × 60 m, CON\n"
                            "    10   threshold 0.0, 0.0  course 100\n")
                   3500 3000)
                  ("" 0 0)))
    (airborne-test--with-world `(("AAAA" . ,(car case)))
      (let ((airport (car (airborne--airports))))
        (should (equal case (list (car case)
                                  (airborne--longest-runway airport nil)
                                  (airborne--longest-runway airport t))))))))

(ert-deftest airborne-test-visited ()
  "The logbook tells the departures, and the destinations with a landing."
  (airborne-test--with-world nil
    (should-not (airborne--visited))
    (store "logbook.json" "{\"Flights\": [
 {\"from\": \"AAAA\", \"to\": \"BBBB\", \"landings\": 1, \"sectors\": null},
 {\"from\": \"AAAA\", \"to\": \"CCCC\", \"landings\": 0},
 {\"from\": \"EEEE\", \"to\": \"HHHH\", \"landings\": 1, \"sectors\": [
  {\"from\": \"EEEE\", \"to\": \"GGGG\", \"landings\": 1},
  {\"from\": \"GGGG\", \"to\": \"HHHH\", \"landings\": 0}]}]}")
    (should (equal (sort (seq-uniq (airborne--visited)) #'string<)
                   '("AAAA" "BBBB" "EEEE" "GGGG")))
    (dolist (bad '("" "[]" "{}" "{\"Flights\": 3}"))
      (store "logbook.json" bad)
      (should-not (airborne--visited)))))

(ert-deftest airborne-test-draw-flight ()
  "The destination suits the duration, the aircraft and the logbook."
  (airborne-test--with-world nil
    (should (equal (airborne-test--destinations "short, up to 2 hours")
                   '("BBBB" "CCCC")))
    (should (equal (airborne-test--destinations "long, over 5 hours")
                   '("DDDD")))
    (should-not (airborne-test--destinations "medium, from 2 to 5 hours"))
    ;; A landing leaves the others, unless there are no others.
    (store "logbook.json" "{\"Flights\": [
 {\"from\": \"DDDD\", \"to\": \"BBBB\", \"landings\": 1}]}")
    (should (equal (airborne-test--destinations "short, up to 2 hours")
                   '("CCCC")))
    (should (equal (airborne-test--destinations "long, over 5 hours")
                   '("DDDD")))
    (should-error (airborne-test--destinations "short, up to 2 hours" "C172")
                  :type 'user-error)
    (should-error (airborne-test--destinations "eternal") :type 'user-error))
  ;; The runway must suit the aircraft, and have an ILS.
  (airborne-test--with-world `(("BBBB" . ,(airborne-test--runway 2700))
                               ("CCCC" . ,(airborne-test--runway 4000 45 "ASP" t)))
    (should (equal (airborne-test--destinations "short, up to 2 hours" "A330")
                   '("BBBB")))
    (should-not (airborne-test--destinations "short, up to 2 hours" "A380")))
  ;; DDDD, at 4448 km, is too far only for this aircraft.
  (airborne-test--with-world nil
    (let ((airborne--requirements '(("A318" 1800 4000) ("A319" 1800 5000))))
      (should-not (airborne-test--destinations "long, over 5 hours" "A318"))
      (should (airborne-test--destinations "long, over 5 hours" "A319")))))

(ert-deftest airborne-test-draw-departure ()
  "A random departure has a runway long enough."
  (airborne-test--with-world `(("AAAA" . ,(airborne-test--runway 1000))
                               ("BBBB" . ,(airborne-test--runway 1000)))
    ;; From CCCC and DDDD only the long flight between them is left.
    (dotimes (_ 10)
      (let ((flight (airborne--draw-flight "A330" "long, over 5 hours" nil)))
        (should (equal (sort (list (plist-get (plist-get flight :from) :code)
                                   (plist-get (plist-get flight :to) :code))
                             #'string<)
                       '("CCCC" "DDDD")))))))

(ert-deftest airborne-test-random-flight ()
  "The command describes the flight, copies the codes and draws again."
  (airborne-test--with-world `(("CCCC" . ,(airborne-test--runway 1000)))
    (save-window-excursion
      (let (kill-ring interprogram-cut-function)
        (airborne-random-flight "short, up to 2 hours" nil "AAAA")
        (should (equal (buffer-string) "\
Partenza: AAAA. Alfa Airport, AA.
Destinazione: BBBB. Città Airport, Beta, BB. Non ci sei mai atterrato. \
Pista con ILS: 4000 metri.
Distanza: 1112 chilometri, circa 1 h 50 min, con Airbus A330-200.
"))
        (should buffer-read-only)
        (dolist (codes '("AAAA" "BBBB" "AAAA BBBB"))
          (call-interactively (key-binding (kbd "RET")))
          (should (equal (car kill-ring) codes))
          (forward-line 1))
        (setq airborne-language "en")
        (store "logbook.json" "{\"Flights\": [
 {\"from\": \"AAAA\", \"to\": \"BBBB\", \"landings\": 1}]}")
        (call-interactively (key-binding (kbd "g")))
        (should (equal (buffer-string) "\
Departure: AAAA. Alfa Airport, AA.
Destination: BBBB. Città Airport, Beta, BB. Runway with ILS: 4000 metres.
Distance: 1112 kilometres, about 1 h 50 min, with Airbus A330-200.
"))
        (should-error (airborne-random-flight "short, up to 2 hours" nil "ZZZZ")
                      :type 'user-error)
        (should-error (airborne-random-flight "medium, from 2 to 5 hours" nil
                                              "AAAA")
                      :type 'user-error)
        (let ((airborne-program "/nonexistent/game"))
          (should-error (airborne-random-flight "short, up to 2 hours")
                        :type 'user-error))))))

(ert-deftest airborne-test-random-flight-prompts ()
  "Only a prefix argument asks for the aircraft and the departure."
  (airborne-test--with-world nil
    (let (prompts answers drawn)
      (cl-letf (((symbol-function 'completing-read)
                 (lambda (prompt &rest _) (push prompt prompts) (pop answers)))
                ((symbol-function 'airborne--draw-flight)
                 (lambda (&rest arguments) (setq drawn arguments) nil)))
        (cl-flet ((run (prefix &rest texts)
                    (setq prompts nil answers texts)
                    (let ((current-prefix-arg prefix))
                      (should-error (call-interactively #'airborne-random-flight)
                                    :type 'user-error))
                    (list (nth 0 drawn) (plist-get (nth 2 drawn) :code)
                          (length prompts))))
          (should (equal (run nil "long, over 5 hours")
                         '("Airbus A330-200" nil 1)))
          (should (equal (run '(4) "A350" "BBBB, Città Airport, Beta, BB"
                              "long, over 5 hours")
                         '("A350" "BBBB" 3)))
          (should (equal (run '(4) "A350" "random" "long, over 5 hours")
                         '("A350" nil 3))))))))

;;;; Problems

(ert-deftest airborne-test-errors ()
  "Failures are told to the user, and are not remembered."
  (airborne-test--with-game airborne-test--only-english
    (should-error (airborne-keys "nonexistent") :type 'user-error))
  (airborne-test--with-game '(("en" . ""))
    (should-error (airborne-keys "") :type 'user-error)
    (should-not airborne--cache))
  (airborne-test--with-game
      `(("en" . ,(concat "Cockpit générique : x\n" airborne-test--english)))
    (should-error (airborne-keys "" "C172") :type 'user-error))
  (let ((airborne-program "/nonexistent/game"))
    (should-error (airborne-keys "") :type 'user-error)))

(ert-deftest airborne-test-aircraft ()
  "The aircraft comes from the settings, with a default."
  (airborne-test--with-game airborne-test--only-english
    (should (equal (airborne--current-aircraft) "Airbus A330-200"))
    (dolist (bad '("" "[]" "{}" "{\"Aircraft\": \"\"}" "{\"Aircraft\": 3}"))
      (store "settings.json" bad)
      (should (equal (airborne--current-aircraft) "A320")))
    (delete-file airborne-settings-file)
    (should (equal (airborne--current-aircraft) "A320"))))

(ert-deftest airborne-test-translation ()
  "Actions left in English are translated, whole or by their switch."
  (airborne-test--with-game
      '(("it" . "- O — legge Crew oxygen supply
- control+O — Crew oxygen supply, spento
- F6 — reads the radar, nearest first
- Q — legge Beacon
- Z — reads another thing
")
        ("en" . "- O — reads Crew oxygen supply
- ctrl+O — Crew oxygen supply, off
- F6 — reads the radar, nearest first
- Q — reads Beacon
- Z — reads another thing
"))
    (store "it.json" "{\"Crew oxygen supply\": \"Alimentazione ossigeno\",
 \"Beacon\": \"Beacon\",
 \"reads the radar, nearest first\": \"legge il radar, dal più vicino\"}")
    (should (equal (airborne-test--lines "it")
                   '("Legge Alimentazione ossigeno: O."
                     "Alimentazione ossigeno, spento: Ctrl+O."
                     "Legge il radar, dal più vicino: F6."
                     "Legge Beacon: Q."
                     "Reads another thing: Z.")))
    ;; Already translated, with a translation that has the English name.
    (store "it.json" "{\"Beacon\": \"Luce Beacon\"}")
    (set-file-times (airborne--translation-file "it") '(20000 0))
    (should (equal (airborne-test--lines "it" "beacon")
                   '("Legge Luce Beacon: Q.")))
    (store "out-it" (string-replace "legge Beacon" "legge Luce Beacon"
                                  (cdar outputs)))
    (setq airborne--cache nil)
    (should (equal (airborne-test--lines "it" "beacon")
                   '("Legge Luce Beacon: Q.")))))

(provide 'airborne-test)

;;; airborne-test.el ends here
