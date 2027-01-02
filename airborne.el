;;; airborne.el --- Keys, checklists and flights for AirBorne  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Michelangelo Rodriguez

;; Author: Michelangelo Rodriguez
;; Version: 0.1.0
;; Package-Requires: ((emacs "29.1"))
;; Keywords: games, accessibility
;; URL: https://github.com/michelangelo-rodriguez/airborne.el

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; `airborne-keys' searches the keys of AirBorne.  Most keys of the game
;; work only after the key that opens their panel, so every line shows
;; the whole sequence:
;;
;;   Left tank pump 1, off: Ctrl+Shift+7, then Ctrl+Q. Fuel.
;;
;; `airborne-describe-key' reads a key, as the game would, and tells what it
;; does.  After the key of a panel it reads another one, or shows all the
;; keys of the panel with C-h.
;;
;; `airborne-guide' shows all the keys as a read-only Org buffer, with a
;; heading for each panel.
;;
;; `airborne-checklist' shows what to check in a phase of the flight, with
;; the keys of the aircraft.
;;
;; `airborne-random-flight' draws a departure and a destination that suit
;; the aircraft, preferring the destinations where you have never landed.
;;
;; The lists come from the game itself, for the aircraft chosen in its
;; settings; with a prefix argument the commands ask for another one.
;; They are in the language of the system, if the game supports it, or in
;; English: `airborne-set-language' chooses another language.
;;
;; The game prints the same list, in the same order, in every language.
;; So this module always reads the English list too, and recognizes the
;; keys by their English description.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)

(defgroup airborne nil
  "Keys, checklists and flights for the AirBorne flight simulator."
  :group 'games)

(defcustom airborne-program "/usr/lib/airborne/Airborne"
  "The AirBorne executable, asked for the list of its keys."
  :type 'file
  :group 'airborne)

(defcustom airborne-settings-file "~/.config/airborne/settings.json"
  "File where AirBorne keeps its settings, among them the aircraft."
  :type 'file
  :group 'airborne)

(defcustom airborne-translations-directory
  "~/.config/airborne/translations/"
  "Directory where AirBorne keeps its translations.
The file languages.json tells which languages the game supports.  The
file of a language, if the game has downloaded it, translates the keys
that the game still lists in English."
  :type 'directory
  :group 'airborne)

(defcustom airborne-airports-file "~/.config/airborne/data/world.airports"
  "File where AirBorne keeps its airports."
  :type 'file
  :group 'airborne)

(defcustom airborne-logbook-file "~/.config/airborne/logbook.json"
  "File where AirBorne keeps the logbook of your flights."
  :type 'file
  :group 'airborne)

(defcustom airborne-language 'locale
  "Language of the keys and of the checklists.
The symbol `locale' means the language of the system.  Otherwise it is
the code of a language, such as \"it\".  English replaces a language that
the game does not support.

The command `airborne-set-language' chooses among the supported languages
and saves the choice."
  :type '(choice (const :tag "Language of the system" locale)
                 (string :tag "Code of a language"))
  :group 'airborne)

(defcustom airborne-key-names nil
  "Your names for some keys, as an alist (KEY . NAME).
KEY is the name that the game gives to the key in English, such as
\"Backspace\"."
  :type '(alist :key-type (string :tag "Key") :value-type (string :tag "Name"))
  :group 'airborne)

(defcustom airborne-keyboard 'locale
  "Your keyboard, one of `airborne--keyboards'.
The game means positions on an American keyboard: for example, its
semicolon is the key on the right of L, which is \"ò\" on an Italian
keyboard.  The symbol `locale' means the keyboard of the country of the
system, or the American one if this module does not know it."
  :type '(choice (const :tag "Keyboard of the country of the system" locale)
                 (const :tag "American" "us")
                 (const :tag "British" "gb")
                 (const :tag "German" "de")
                 (const :tag "Italian" "it")
                 (const :tag "Portuguese" "pt")
                 (const :tag "Spanish" "es"))
  :group 'airborne)

(defconst airborne--keyboards
  '(("us" "!@#$%^&*()" ?< ?\; ?:)
    ("gb" "!\"£$%^&*()" ?< ?\; ?:)
    ("de" "!\"§$%&/()=" ?\; ?ö ?Ö)
    ("it" "!\"£$%&/()=" ?\; ?ò ?ç)
    ("pt" "!\"#$%&/()=" ?\; ?ç ?Ç)
    ("es" "!\"·$%&/()=" ?\; ?ñ ?Ñ))
  "Keyboards, as (CODE DIGITS COMMA SEMICOLON SHIFTED).
DIGITS are the characters of the digits from 1 to 0 with the shift key, and
COMMA the one of the comma.  SEMICOLON and SHIFTED are the characters of
the key on the right of L.")

(defconst airborne-aircraft
  '("A318" "A319" "A320" "A321" "A330" "A350" "A380")
  "Aircraft proposed by the commands with a prefix argument.")

;;;; Texts

(defconst airborne--texts
  '(("it"
     ;; Lists.
     (", then " . ", poi ")
     ;; Random flight.
     ("Departure: %s. %s." . "Partenza: %s. %s.")
     ("Destination: %s. %s." . "Destinazione: %s. %s.")
     (" You have never landed there." . " Non ci sei mai atterrato.")
     ("Runway with ILS: %d metres." . "Pista con ILS: %d metri.")
     ("Distance: %d kilometres, about %d h %02d min, with %s."
      . "Distanza: %d chilometri, circa %d h %02d min, con %s.")
     ("Without panel" . "Senza pannello")
     ("Done" . "Fatto")
     ("keys not found for this aircraft" . "tasti non trovati per questo aereo")
     ("MFD, the MCDU" . "MFD, cioè MCDU")
     ;; Keys of the display.
     ("goes to the previous line" . "va alla riga precedente")
     ("goes to the next line" . "va alla riga successiva")
     ("goes to the left side of the page" . "va al lato sinistro della pagina")
     ("goes to the right side of the page" . "va al lato destro della pagina")
     ("reads the current line again" . "rilegge la riga corrente")
     ("reads the whole page" . "legge tutta la pagina")
     ("goes to the next page" . "va alla pagina successiva")
     ("scrolls a long page back" . "scorre indietro una pagina lunga")
     ("scrolls a long page forward" . "scorre avanti una pagina lunga")
     ("presses the key beside the current line"
      . "preme il tasto accanto alla riga corrente")
     ("erases the last character typed, or the message"
      . "cancella l'ultimo carattere scritto, o il messaggio")
     ("opens the initialization page" . "apre la pagina di inizializzazione")
     ("opens the flight plan page" . "apre la pagina del piano di volo")
     ("opens the direct-to page" . "apre la pagina del diretto a un punto")
     ("opens the performance page" . "apre la pagina delle prestazioni")
     ("opens the progress page" . "apre la pagina di avanzamento del volo")
     ("opens the radio navigation page" . "apre la pagina di radionavigazione")
     ("opens the fuel prediction page"
      . "apre la pagina di previsione del carburante")
     ("opens the data index" . "apre l'indice dei dati")
     ("opens the secondary flight plan" . "apre il piano di volo secondario")
     ("presses the left key of line %d" . "preme il tasto sinistro della riga %d")
     ("presses the right key of line %d" . "preme il tasto destro della riga %d")
     ("inserts the pending changes in the flight plan"
      . "inserisce le modifiche in attesa nel piano di volo")
     ("discards the pending changes to the flight plan"
      . "scarta le modifiche in attesa nel piano di volo")
     ("activates the approach phase" . "attiva la fase di avvicinamento")
     ;; What the keys of a checklist do.
     ("reads" . "legge") ("sets" . "imposta") ("applies" . "inserisce")
     ("extends" . "estende") ("retracts" . "ritira") ("arms" . "arma")
     ("raises" . "alza") ("lowers" . "abbassa") ("increases" . "aumenta")
     ("turns on" . "accende") ("turns off" . "spegne") ("starts" . "avvia")
     ("opens" . "apre") ("closes" . "chiude") ("closes the bleed" . "chiude l'aria")
     ("calls" . "chiama") ("calls the passengers" . "chiama i passeggeri")
     ("disconnects" . "scollega") ("checks" . "verifica") ("tests" . "prova")
     ("reads the conditions" . "legge le condizioni")
     ("reads the APU" . "legge l'APU")
     ("asks for ground power" . "chiede l'alimentazione")
     ("opens the interphone" . "apre l'interfono")
     ("opens the tablet" . "apre il tablet")
     ("opens the radio" . "apre la radio")
     ("opens the list" . "apre l'elenco")
     ;; Phases.
     ("1. Before engine start" . "1. Prima dell'avviamento")
     ("2. After engine start, before releasing the brake"
      . "2. Dopo l'avviamento, prima di togliere il freno")
     ("3. Before entering the runway" . "3. Prima di entrare in pista")
     ("4. After take-off" . "4. Dopo il decollo")
     ("5. Before landing" . "5. Prima dell'atterraggio")
     ("6. After landing, off the runway"
      . "6. Dopo l'atterraggio, fuori dalla pista")
     ("7. At the stand" . "7. Al parcheggio")
     ;; Things to check.
     ("Parking brake set" . "Freno di stazionamento inserito")
     ("Boarding complete" . "Imbarco completato")
     ("Load sheet accepted, in the load and fuel page of the tablet"
      . "Scheda di carico accettata, in Carico e carburante")
     ("Take-off data sent and inserted, in the take-off performance page"
      . "Dati di decollo inviati e inseriti, in Prestazioni di decollo")
     ("Departure clearance received and read back"
      . "Autorizzazione alla partenza ricevuta e ripetuta")
     ("Transponder code set" . "Codice del transponder impostato")
     ("Doors closed" . "Porte chiuse")
     ("APU started, then wait until it is available"
      . "APU avviata, poi aspetta che sia disponibile")
     ("APU bleed open, once the APU is available"
      . "Aria dell'APU aperta, dopo che l'APU è disponibile")
     ("APU generators on" . "Generatori dell'APU accesi")
     ("Ground power disconnected, after the APU generators"
      . "Alimentazione da terra scollegata, dopo i generatori dell'APU")
     ("Fuel pumps on" . "Pompe del carburante accese")
     ("Crossfeed off" . "Alimentazione incrociata spenta")
     ("Beacon light on" . "Luce beacon accesa")
     ("Seat belt signs on" . "Cinture di sicurezza accese")
     ("All engines stable" . "Tutti i motori stabili")
     ("Engine selector on normal" . "Selettore dei motori su normale")
     ("APU bleed closed, then APU off"
      . "Aria dell'APU chiusa, poi APU spenta")
     ("Anti-ice of all engines, with moisture and below ten degrees"
      . "Antighiaccio di tutti i motori, con umidità e meno di dieci gradi")
     ("Flaps as in the take-off data" . "Flap come nei dati di decollo")
     ("Spoilers retracted, then armed" . "Spoiler rientrati, poi armati")
     ("Autobrake on maximum, or RTO" . "Frenata automatica al massimo, o RTO")
     ("Trim as in the take-off data" . "Trim come nei dati di decollo")
     ("Flight controls checked, if you are flying"
      . "Comandi di volo verificati, se li hai tu")
     ("Weather radar on" . "Radar meteorologico acceso")
     ("TCAS on TA/RA" . "TCAS su TA/RA")
     ("Take-off configuration tested" . "Prova della configurazione di decollo")
     ("Checklists of the game: after start and taxi"
      . "Checklist del gioco: Dopo l'avviamento e Rullaggio")
     ("Taxi checklist of the game complete"
      . "Checklist Rullaggio del gioco completata")
     ("Transponder replying" . "Transponder in risposta")
     ("Cabin ready" . "Cabina pronta")
     ("Strobe lights on" . "Luci stroboscopiche accese")
     ("Landing lights on" . "Luci di atterraggio accese")
     ("Tower frequency" . "Frequenza della torre")
     ("Landing gear up" . "Carrello rientrato")
     ("Flaps retracted" . "Flap rientrati")
     ("Spoilers retracted and disarmed" . "Spoiler rientrati e disarmati")
     ("Altimeter on standard, above the transition altitude"
      . "Altimetro standard, sopra l'altitudine di transizione")
     ("Landing lights off, above 10,000 feet"
      . "Luci di atterraggio spente, sopra i 3000 metri")
     ("APU off" . "APU spenta")
     ("Engine anti-ice, according to the conditions"
      . "Antighiaccio dei motori, secondo le condizioni")
     ("Cabin service" . "Servizio in cabina")
     ("Altimeter on the pressure of the airport"
      . "Altimetro con la pressione dell'aeroporto")
     ("Landing lights on, below 10,000 feet"
      . "Luci di atterraggio accese, sotto i 3000 metri")
     ("Autobrake" . "Frenata automatica")
     ("Spoilers armed" . "Spoiler armati")
     ("Landing gear down" . "Carrello giù")
     ("Flaps for landing" . "Flap per l'atterraggio")
     ("Landing clearance" . "Autorizzazione all'atterraggio")
     ("Spoilers retracted" . "Spoiler rientrati")
     ("Strobe lights lowered" . "Luci stroboscopiche abbassate")
     ("Landing lights off" . "Luci di atterraggio spente")
     ("Weather radar off" . "Radar meteorologico spento")
     ("TCAS on standby" . "TCAS in standby")
     ("APU started, before stopping the engines"
      . "APU avviata, prima di spegnere i motori")
     ("APU generators on, once the APU is available"
      . "Generatori dell'APU accesi, quando l'APU è disponibile")
     ("APU or ground power, before stopping the engines"
      . "APU o alimentazione da terra, prima di spegnere i motori")
     ("Engine anti-ice off" . "Antighiaccio dei motori spento")
     ("Engines off" . "Motori spenti")
     ("Beacon light off, with the engines stopped"
      . "Luce beacon spenta, a motori fermi")
     ("Seat belt signs off" . "Cinture di sicurezza spente")
     ("Fuel pumps off" . "Pompe del carburante spente")
     ("Bridge, then disembarking from the cabin menu"
      . "Passerella, poi sbarco dal menu della cabina")
     ("Parking checklist of the game" . "Checklist Parcheggio del gioco")))
  "Translations of the texts of this module, as (LANGUAGE (ENGLISH . TEXT)...).
The game translates the keys, but not these texts, which are in English
for the languages that are not here.")

(defun airborne--text (text language)
  "Return TEXT, one of the texts of this module, in LANGUAGE."
  (or (cdr (assoc text (cdr (assoc language airborne--texts)))) text))

(defconst airborne--display-keys
  `((("Up") "goes to the previous line")
    (("Down") "goes to the next line")
    (("Left") "goes to the left side of the page")
    (("Right") "goes to the right side of the page")
    (("F9") "reads the current line again")
    (("shift+F9") "reads the whole page")
    (("Tab") "goes to the next page")
    (("PageUp") "scrolls a long page back")
    (("PageDown") "scrolls a long page forward")
    (("Enter") "presses the key beside the current line")
    (("Backspace") "erases the last character typed, or the message")
    (("ctrl+I") "opens the initialization page")
    (("ctrl+F") "opens the flight plan page")
    (("ctrl+D") "opens the direct-to page")
    (("ctrl+P") "opens the performance page")
    (("ctrl+G") "opens the progress page")
    (("ctrl+R") "opens the radio navigation page")
    (("ctrl+U") "opens the fuel prediction page")
    (("ctrl+A") "opens the data index")
    (("ctrl+S") "opens the secondary flight plan")
    ,@(mapcan (lambda (row)
                (let ((key (format "F%d" (+ row 2))))
                  `(((,key) "presses the left key of line %d" ,row)
                    ((,(concat "shift+" key))
                     "presses the right key of line %d" ,row))))
              (number-sequence 1 6))
    (("ctrl+F" "shift+F8") "inserts the pending changes in the flight plan")
    (("ctrl+F" "F8") "discards the pending changes to the flight plan")
    (("ctrl+P" "F8" "F8") "activates the approach phase"))
  "Keys of the flight management display, as (KEYS ACTION [LINE]).
The game does not list them.  They work after the key that opens the
display, the MCDU or MFD, and are the same on every aircraft that has it.
Source: https://app-suite.eu/airborne/help/mcdu")

(defconst airborne--checklists
  (let ((brake '("reads" . "reads the parking brake"))
        (flaps '(("reads" . "reads the flaps")
                 ("extends" . "extends the flaps")
                 ("retracts" . "retracts the flaps")))
        (spoilers '("reads" . "reads the spoilers"))
        (arm '("arms" . "arms the spoilers.*"))
        (retract '("retracts" . "retracts the spoilers"))
        (autobrake '(("reads" . "reads the autobrake")
                     ("increases" . "autobrake one step up.*")))
        (tcas '("reads" . "reads the T CAS mode"))
        (belts "Seat belt signs, ")
        (landing ".* landing light, ")
        (pumps ".*\\(?:tank\\|wing\\) .*pump.*, ")
        (ice "Engine .* anti-ice, ")
        (apu-start '(("turns on" . "A P U master, on")
                     ("starts" . "A P U start, on")))
        (apu-power '("turns on" . "A P U generator.*, on"))
        (ice-read '("reads the conditions" . "reads the icing conditions.*"))
        (cabin '("opens the interphone" . "opens the cabin handset"))
        (tablet '("opens the tablet" . "opens the tablet"))
        (radio '("opens the radio" . "opens the radio menu"))
        (checklists '("opens the list" . "opens the list of checklists"))
        (test '("tests" . "tests the take-off configuration.*")))
    `(("1. Before engine start"
       ("Parking brake set" ,brake ("applies" . "sets the parking brake"))
       ("Boarding complete" ("reads" . "reads the boarding")
        ("calls the passengers" . "calls the bridge.*"))
       ("Load sheet accepted, in the load and fuel page of the tablet" ,tablet)
       ("Take-off data sent and inserted, in the take-off performance page"
        ,tablet)
       ("Departure clearance received and read back" ,radio)
       ("Transponder code set" ("sets" . "squawks the code.*")
        ("reads" . "reads the code, the mode.*"))
       ("Doors closed" ("closes" . "closes the doors"))
       ("APU started, then wait until it is available" ,@apu-start)
       ("APU bleed open, once the APU is available"
        ("opens" . "A P U bleed, on"))
       ("APU generators on" ,apu-power)
       ("Ground power disconnected, after the APU generators"
        ("reads" . "reads the ground power")
        ("disconnects" . "asks the ground crew to take the ground power.*"))
       ("Fuel pumps on"
        ("turns on" . ,(concat pumps "\\(?:on\\|auto\\)")))
       ("Crossfeed off" ("turns off" . "Crossfeed, off"))
       ("Beacon light on" ("turns on" . "Beacon, on"))
       ("Seat belt signs on" ("turns on" . ,(concat belts "on"))))
      ("2. After engine start, before releasing the brake"
       ("All engines stable" ("reads" . "reads each engine"))
       ("Engine selector on normal" ("reads" . "reads Engine mode selector")
        ("lowers" . "Engine mode selector, one position down"))
       ("APU bleed closed, then APU off"
        ("closes the bleed" . "A P U bleed, off")
        ("turns off" . "A P U master, off"))
       ("Anti-ice of all engines, with moisture and below ten degrees"
        ,ice-read ("turns on" . ,(concat ice "on")))
       ("Flaps as in the take-off data" ,@flaps)
       ("Spoilers retracted, then armed" ,spoilers ,retract ,arm)
       ("Autobrake on maximum, or RTO" ,@autobrake)
       ("Trim as in the take-off data" ("reads" . "reads the pitch trim"))
       ("Flight controls checked, if you are flying"
        ("checks" . "on the ground, checks the flight controls.*"))
       ("Weather radar on" ("turns on" . "weather radar on"))
       ("TCAS on TA/RA" ,tcas ("raises" . "T CAS one position up.*"))
       ("Take-off configuration tested" ,test)
       ("Checklists of the game: after start and taxi" ,checklists))
      ("3. Before entering the runway"
       ("Taxi checklist of the game complete" ,checklists)
       ("Take-off configuration tested" ,test)
       ("Flaps as in the take-off data" ,@flaps)
       ("Transponder replying" ("reads" . "reads the code, the mode.*")
        ("turns on" . "transponder replying"))
       ("TCAS on TA/RA" ,tcas ("raises" . "T CAS one position up.*"))
       ("Cabin ready" ,cabin)
       ("Strobe lights on" ("reads" . "reads Strobes")
        ("raises" . "Strobes, one position up"))
       ("Landing lights on" ("turns on" . ,(concat landing "on")))
       ("Tower frequency" ,radio))
      ("4. After take-off"
       ("Landing gear up" ("reads" . "reads the landing gear")
        ("retracts" . "raises the landing gear"))
       ("Flaps retracted" ,@flaps)
       ("Spoilers retracted and disarmed" ,spoilers ,retract)
       ("Altimeter on standard, above the transition altitude"
        ("sets" . "sets standard.*"))
       ("Landing lights off, above 10,000 feet"
        ("turns off" . ,(concat landing "off")))
       ("APU off" ("reads" . "reads A P U master")
        ("turns off" . "A P U master, off"))
       ("Engine anti-ice, according to the conditions" ,ice-read
        ("turns on" . ,(concat ice "on"))
        ("turns off" . ,(concat ice "off")))
       ("Cabin service" ,cabin))
      ("5. Before landing"
       ("Altimeter on the pressure of the airport"
        ("reads" . "reads the altimeter")
        ("raises" . "winds the altimeter up")
        ("lowers" . "winds the altimeter down"))
       ("Seat belt signs on" ("turns on" . ,(concat belts "on")))
       ("Landing lights on, below 10,000 feet"
        ("turns on" . ,(concat landing "on")))
       ("Engine anti-ice, according to the conditions" ,ice-read
        ("turns on" . ,(concat ice "on")))
       ("Autobrake" ,@autobrake)
       ("Spoilers armed" ,spoilers ,arm)
       ("Landing gear down" ("reads" . "reads the landing gear")
        ("lowers" . "lowers the landing gear"))
       ("Flaps for landing" ,@flaps)
       ("Cabin ready" ,cabin)
       ("Landing clearance" ,radio))
      ("6. After landing, off the runway"
       ("Spoilers retracted" ,spoilers ,retract)
       ("Flaps retracted" ,@flaps)
       ("Strobe lights lowered" ("reads" . "reads Strobes")
        ("lowers" . "Strobes, one position down"))
       ("Landing lights off" ("turns off" . ,(concat landing "off")))
       ("Weather radar off" ("turns off" . "weather radar off"))
       ("TCAS on standby" ,tcas ("lowers" . "T CAS one position down.*"))
       ("APU started, before stopping the engines" ,@apu-start)
       ("APU generators on, once the APU is available" ,apu-power))
      ("7. At the stand"
       ("Parking brake set" ,brake ("applies" . "sets the parking brake"))
       ("APU or ground power, before stopping the engines"
        ("reads the APU" . "reads A P U start")
        ("asks for ground power" . "asks the ground crew for ground power"))
       ("Engine anti-ice off" ("turns off" . ,(concat ice "off")))
       ("Engines off" ("turns off" . "Engine .* master, off"))
       ("Beacon light off, with the engines stopped"
        ("turns off" . "Beacon, off"))
       ("Seat belt signs off" ("turns off" . ,(concat belts "off")))
       ("Fuel pumps off" ("turns off" . ,(concat pumps "off")))
       ("Bridge, then disembarking from the cabin menu"
        ("calls" . "calls the bridge.*") ,cabin)
       ("Parking checklist of the game" ,checklists))))
  "What to check in each phase, as (PHASE (ITEM (VERB . REGEXP)...)...).
REGEXP matches whole actions of the English list of the game, so the keys
are those of each aircraft, and VERB tells what they do.  PHASE, ITEM and
VERB are translated by `airborne--texts'.")

;;;; The language

(defconst airborne--languages
  '(("ar" . "Arabic") ("es" . "Spanish") ("fa" . "Persian") ("fr" . "French")
    ("it" . "Italian") ("pl" . "Polish") ("pt" . "Portuguese")
    ("ru" . "Russian") ("tr" . "Turkish") ("zh" . "Chinese"))
  "Languages of AirBorne, used when the game does not tell them.")

(defun airborne--read-json (file)
  "Return the hash table in the JSON FILE, or nil if it cannot be read."
  (ignore-errors
    (with-temp-buffer
      (let ((coding-system-for-read 'utf-8-unix))
        (insert-file-contents file))
      (json-parse-buffer))))

(defun airborne--supported-languages ()
  "Return the languages that the game supports, as an alist (CODE . NAME).
A language without translated sentences is not supported."
  (cons '("en" . "English")
        (or (ignore-errors
              (mapcan
               (lambda (language)
                 (and (> (gethash "approved" language) 0)
                      (list (cons (gethash "tag" language)
                                  (upcase-initials
                                   (gethash "name" language))))))
               (gethash "languages"
                        (airborne--read-json
                         (expand-file-name
                          "languages.json"
                          airborne-translations-directory)))))
            airborne--languages)))

(defun airborne--system-locale ()
  "Return the locale of the system, such as \"it_IT.UTF-8\", or nil."
  (seq-find (lambda (value) (and value (not (string-empty-p value))))
            (mapcar #'getenv '("LC_ALL" "LC_MESSAGES" "LANG"))))

(defun airborne--system-languages ()
  "Return the languages of the system, the preferred one first."
  (let ((locale (airborne--system-locale)))
    ;; As in gettext, LANGUAGE does not count in the "C" locale.
    (unless (or (null locale)
                (string-match-p "\\`\\(?:C\\|POSIX\\)\\(?:\\.\\|\\'\\)" locale))
      (append (split-string (or (getenv "LANGUAGE") "") ":" t)
              (list locale)))))

(defun airborne--language ()
  "Return the code of the language to use, from `airborne-language'."
  (let ((supported (airborne--supported-languages)))
    (or (seq-some (lambda (name)
                    ;; "it_IT.UTF-8" and "it-IT" are "it".
                    (car (assoc (downcase (car (split-string name "[-_.@]")))
                                supported)))
                  (if (member airborne-language '(locale "locale"))
                      (airborne--system-languages)
                    (list airborne-language)))
        "en")))

(defun airborne--language-choices ()
  "Return the choices of `airborne-set-language', as (LABEL . VALUE)."
  (let* ((supported (airborne--supported-languages))
         (airborne-language 'locale)
         (system (cdr (assoc (airborne--language) supported))))
    (cons (cons (format "locale (language of the system: %s)" system) 'locale)
          (mapcar (lambda (language)
                    (cons (format "%s (%s)" (cdr language) (car language))
                          (car language)))
                  supported))))

(declare-function custom-file "cus-edit" (&optional no-error))

;;;###autoload
(defun airborne-set-language (language)
  "Use LANGUAGE for the keys and the checklists, and save the choice.
LANGUAGE is the code of a language that the game supports, or the symbol
`locale' for the language of the system.  The buffers already open keep
their language until the next search or checklist."
  (interactive
   (let* ((choices (airborne--language-choices))
          (completion-ignore-case t))
     (list (cdr (assoc (completing-read
                        "AirBorne language: " choices nil t nil nil
                        (car (rassoc airborne-language choices)))
                       choices)))))
  (unless (or (eq language 'locale)
              (assoc language (airborne--supported-languages)))
    (user-error "AirBorne does not support the language \"%s\"" language))
  (customize-save-variable 'airborne-language language)
  (message "AirBorne language: %s%s"
           (car (rassoc language (airborne--language-choices)))
           ;; "emacs -q" does not save the customizations.
           (if (custom-file t) "" ", not saved")))

;;;; The keyboard

(defun airborne--keyboard ()
  "Return the keyboard to use, an element of `airborne--keyboards'."
  (or (assoc (if (eq airborne-keyboard 'locale)
                 (cdr (assoc (car (split-string (or (airborne--system-locale) "")
                                                "[.@]"))
                             '(("en_GB" . "gb") ("de_DE" . "de") ("de_AT" . "de")
                               ("it_IT" . "it") ("pt_PT" . "pt")
                               ("es_ES" . "es"))))
               airborne-keyboard)
             airborne--keyboards)
      (assoc "us" airborne--keyboards)))

(defun airborne--canonical-key (key)
  "Return KEY, written as in the English list, in a form fit for comparison."
  (let ((parts (split-string (downcase key) "\\+")))
    (string-join (append (sort (butlast parts) #'string<) (last parts)) "+")))

(defconst airborne--event-names
  '((up . "Up") (down . "Down") (left . "Left") (right . "Right")
    (prior . "PageUp") (next . "PageDown") (home . "Home") (end . "End")
    (return . "Enter") (tab . "Tab") (backtab . "shift+Tab")
    (iso-lefttab . "shift+Tab") (backspace . "Backspace") (escape . "Escape")
    (?\s . "Space") (?, . "comma"))
  "Names that the game gives in English to some events of Emacs.")

(defun airborne--character-name (character)
  "Return the name of the key that types CHARACTER on the keyboard in use.
The name is the one of the game in English, after \"shift+\" if it needs the
shift key."
  (pcase-let* ((`(,_code ,digits ,comma ,semicolon ,shifted)
                (airborne--keyboard))
               (digit (seq-position digits character)))
    (cond (digit (format "shift+%d" (% (1+ digit) 10)))
          ((eql character comma) "shift+comma")
          ((eql character semicolon) "semicolon")
          ((eql character shifted) "shift+semicolon")
          (t (char-to-string character)))))

(defun airborne--event-key (event)
  "Return the canonical name in the game of the key EVENT, or nil."
  ;; `event-modifiers' first: it parses the symbols that Emacs has not
  ;; received yet, and `event-basic-type' does not.
  (let* ((modifiers (event-modifiers event))
         (base (event-basic-type event))
         (name (cond
                ;; C-@ is Ctrl+Shift+2 on an American keyboard.  Elsewhere it
                ;; can only be how a terminal sends Ctrl+Space.
                ((and (eql event 0)
                      (not (seq-position (nth 1 (airborne--keyboard)) ?@)))
                 "Space")
                ((cdr (assq base airborne--event-names)))
                ((characterp base) (airborne--character-name base))
                ((and (symbolp base)
                      (string-match-p "\\`f[0-9]+\\'" (symbol-name base)))
                 (symbol-name base)))))
    (when name
      (airborne--canonical-key
       (string-join
        (append (and (memq 'control modifiers) '("ctrl"))
                (and (or (memq 'meta modifiers) (memq 'alt modifiers)) '("alt"))
                (and (memq 'shift modifiers)
                     (not (string-prefix-p "shift+" name))
                     '("shift"))
                (list name))
        "+")))))

;;;; Reading the list

(defvar airborne--cache nil
  "Last list of keys read, as (IDENTITY . ENTRIES).
IDENTITY tells the aircraft, the language, the names of the keys, the
keyboard, and the versions of the program and of its translation.")

;; The entries depend on this file too: loading it again must forget them.
(setq airborne--cache nil)

(defvar airborne-keys-history nil
  "Searches made with `airborne-keys'.")

(defun airborne--current-aircraft ()
  "Return the aircraft chosen in the settings of AirBorne, or \"A320\"."
  (let* ((settings (airborne--read-json airborne-settings-file))
         (name (and (hash-table-p settings) (gethash "Aircraft" settings))))
    (if (and (stringp name) (not (string-empty-p name))) name "A320")))

(defun airborne--parse-keys ()
  "Return the sections of the current buffer, a list printed by the game.
Each section is (PREFIX PANEL (KEY . ACTION)...), where PREFIX is the key
that opens PANEL.  Both are nil for the keys that need no panel."
  (let ((sections (list (list nil nil))))
    (goto-char (point-min))
    (while (not (eobp))
      (let ((line (buffer-substring-no-properties (pos-bol) (pos-eol))))
        (cond
         ((string-match "\\`### \\(.+?\\) — \\(.+\\)\\'" line)
          (let ((panel (match-string 2 line))
                (prefix (match-string 1 line)))
            ;; The keys of the panels are in French in every language.
            (push (list panel (string-replace "maj" "shift" prefix)) sections)))
         ((string-prefix-p "## " line)
          (push (list nil nil) sections))
         ;; A line in parentheses tells the positions of a switch.
         ((string-match "\\`- \\([^(].*?\\) — \\(.+\\)\\'" line)
          (push (cons (match-string 1 line) (match-string 2 line))
                (car sections)))))
      (forward-line 1))
    (seq-filter (lambda (section) (or (car section) (cddr section)))
                (mapcar #'nreverse (nreverse sections)))))

(defun airborne--aligned-p (english local)
  "Return non-nil if the sections ENGLISH and LOCAL list the same keys."
  (equal (mapcar (lambda (section) (cons (car section) (length section)))
                 english)
         (mapcar (lambda (section) (cons (car section) (length section)))
                 local)))

(defun airborne--part-names (english local)
  "Return a hash table with the names of the keys in the sections LOCAL.
Its keys are the names in the sections ENGLISH."
  (let ((names (make-hash-table :test #'equal)))
    (seq-mapn (lambda (english local)
                (seq-mapn (lambda (english local)
                            (seq-mapn (lambda (english local)
                                        (puthash english local names))
                                      (split-string (car english) "\\+")
                                      (split-string (car local) "\\+")))
                          (cddr english) (cddr local)))
              english local)
    names))

(defun airborne--key-label (key names language)
  "Return the name of KEY, written as in the English list, in LANGUAGE.
NAMES is the result of `airborne--part-names'."
  (mapconcat
   (lambda (part)
     (let ((name (gethash part names part)))
       (cond ((cdr (assoc part airborne-key-names #'string-equal-ignore-case)))
             ((and (equal part "semicolon")
                   (not (eql (nth 3 (airborne--keyboard)) ?\;)))
              (char-to-string (nth 3 (airborne--keyboard))))
             ;; The game leaves this one in English.
             ((and (equal part "shift") (equal language "it")) "Maiusc")
             ((equal part "shift") (upcase-initials name))
             ((member name '("ctrl" "control")) "Ctrl")
             ((equal name "alt") "Alt")
             ((equal name "Escape") "Esc")
             ((equal name "PageUp") "Page Up")
             ((equal name "PageDown") "Page Down")
             (t name))))
   (split-string key "\\+")
   "+"))

(defun airborne--translate (english local texts)
  "Return LOCAL, the translation of the action ENGLISH made by the game.
If the game has left all of it in English, or the name of its switch, as
in \"legge Crew oxygen supply\", take it from the hash table TEXTS."
  (let* ((name (cond ((string-prefix-p "reads " english)
                      (substring english 6))
                     ((string-match "\\`\\(.+\\), [^,]+\\'" english)
                      (match-string 1 english))))
         (translation (and name (gethash name texts))))
    (cond ((and (equal english local) (gethash english texts)))
          ((and translation
                (string-search name local)
                (not (string-search translation local)))
           (string-replace name translation local))
          (t local))))

(defun airborne--entry (prefix panel keys action english language)
  "Return the entry of the key sequence KEYS, a list of names of keys.
PREFIX, PANEL, ACTION, ENGLISH and LANGUAGE are as in `airborne--make-entries'."
  (let* ((then (airborne--text ", then " language))
         (key (string-join keys then)))
    (list :action action :english english :key key
          :keys (if prefix (concat prefix then key) key)
          :panel panel :prefix prefix)))

(defun airborne--make-entries (english local language texts)
  "Return the entries of the sections ENGLISH and LOCAL of the same list.
LOCAL is in LANGUAGE, and TEXTS is the hash table of its translations.
Each entry is a plist with :action, :english, the action in English, :key,
:keys, the whole sequence, :panel and :prefix, the key that opens the
panel.  The last two are nil for the keys that need no panel.

For `airborne-describe-key', :event and :prefix-event are the canonical
names of the key and of the prefix, and :display is non-nil for the keys of
`airborne--display-keys'.  The first is nil for a sequence of these."
  (let* ((names (airborne--part-names english local))
         (label (lambda (key) (airborne--key-label key names language))))
    (apply
     #'append
     (seq-mapn
      (lambda (english local)
        (let ((prefix (and (car english) (funcall label (car english))))
              (prefix-event (and (car english)
                                 (airborne--canonical-key (car english))))
              (panel (cadr local)))
          (when (equal (cadr english) "M F D")
            (setq panel (airborne--text "MFD, the MCDU" language)))
          (if (and (null (cddr english))
                   (member (cadr english) '("MCDU" "M F D")))
              ;; If a new version of the game lists these keys, trust it.
              (mapcar (lambda (row)
                        (nconc
                         (airborne--entry
                          prefix panel (mapcar label (car row))
                          (apply #'format (airborne--text (cadr row) language)
                                 (cddr row))
                          (apply #'format (cdr row)) language)
                         (list :display t :prefix-event prefix-event
                               :event (and (null (cdar row))
                                           (airborne--canonical-key
                                            (caar row))))))
                      airborne--display-keys)
            (seq-mapn (lambda (english local)
                        (nconc
                         (airborne--entry
                          prefix panel (list (funcall label (car english)))
                          (airborne--translate (cdr english) (cdr local) texts)
                          (cdr english) language)
                         (list :prefix-event prefix-event
                               :event (airborne--canonical-key
                                       (car english)))))
                      (cddr english) (cddr local)))))
      english local))))

(defun airborne--ask-keys (aircraft language)
  "Ask the game for the keys of AIRCRAFT in LANGUAGE, and return their sections."
  (with-temp-buffer
    ;; "keys" must stay the first argument: with an argument that it
    ;; does not know, the program starts the game.
    (let* ((coding-system-for-read 'utf-8-unix)
           (coding-system-for-write 'utf-8-unix)
           (status (call-process airborne-program nil '(t nil) nil
                                 "keys" aircraft "--lang" language))
           (sections (and (eql status 0) (airborne--parse-keys))))
      (unless sections
        (user-error "AirBorne did not list the keys of %s" aircraft))
      (goto-char (point-min))
      ;; The game says it in French in every language.
      (when (search-forward "Cockpit générique" nil t)
        (user-error "AirBorne has no list of keys for %s" aircraft))
      sections)))

(defun airborne--translation-file (language)
  "Return the file with the translation of the game in LANGUAGE."
  (expand-file-name (concat language ".json") airborne-translations-directory))

(defun airborne--read-keys (aircraft language)
  "Ask the game for the keys of AIRCRAFT, and return their entries in LANGUAGE."
  (unless (file-executable-p airborne-program)
    (user-error "Cannot find AirBorne in %s" airborne-program))
  (let* ((english (airborne--ask-keys aircraft "en"))
         (local (if (equal language "en")
                    english
                  (airborne--ask-keys aircraft language)))
         (texts (airborne--read-json (airborne--translation-file language))))
    (airborne--make-entries
     english
     ;; Never give a key the description of another one.
     (if (airborne--aligned-p english local) local english)
     language
     (if (hash-table-p texts) texts (make-hash-table)))))

(defun airborne--entries (aircraft language)
  "Return the entries of AIRCRAFT in LANGUAGE, reading them once.
The game copies the whole list to its log every time it prints it."
  (let ((identity (list aircraft language airborne-key-names
                        (airborne--keyboard)
                        (mapcar (lambda (file)
                                  (cons file
                                        (file-attribute-modification-time
                                         (file-attributes file))))
                                (list airborne-program
                                      (airborne--translation-file
                                       language))))))
    (unless (equal identity (car airborne--cache))
      (setq airborne--cache
            (cons identity (airborne--read-keys aircraft language))))
    (cdr airborne--cache)))

;;;; Searching

(defun airborne--entry-line (entry &optional no-panel)
  "Return the line that describes ENTRY, the action first.
The name of the panel ends the line, unless NO-PANEL is non-nil."
  (let ((action (plist-get entry :action))
        (panel (plist-get entry :panel)))
    (concat (upcase (substring action 0 1)) (substring action 1)
            ": " (plist-get entry :keys) "."
            (and panel (not no-panel) (concat " " panel ".")))))

(defconst airborne--word-endings
  '(("en" . "s") ("es" . "s") ("fr" . "s") ("it" . "[aeio]") ("pt" . "s"))
  "Regexps for the ending of a word that a search ignores, by language.
They let a plural find the singular, and in Italian the reverse too.")

(defun airborne--word-regexp (word language)
  "Return a regexp for the words of LANGUAGE that begin like WORD.
The ending of a long WORD is ignored: see `airborne--word-endings'."
  (let ((ending (cdr (assoc language airborne--word-endings))))
    ;; There are no spaces between Chinese words.
    (concat (unless (equal language "zh") "\\_<")
            (regexp-quote
             (if (and ending
                      (string-match-p
                       (concat "\\`[[:alpha:]]\\{3,\\}" ending "\\'") word))
                 (substring word 0 -1)
               word)))))

(defun airborne--search (query entries language)
  "Return the ENTRIES whose line has all the words of QUERY, in any order.
The words are in LANGUAGE."
  (let ((case-fold-search t)
        (regexps (mapcar (lambda (word) (airborne--word-regexp word language))
                         (split-string query))))
    (with-syntax-table (standard-syntax-table)
      (seq-filter
       (lambda (entry)
         (let ((line (airborne--entry-line entry)))
           (seq-every-p (lambda (regexp) (string-match-p regexp line))
                        regexps)))
       entries))))

;;;; The list of the results

(defvar-local airborne--aircraft nil
  "Aircraft whose keys are in the current buffer.")

(defvar-keymap airborne-keys-mode-map
  :doc "Keymap of `airborne-keys-mode'."
  :parent special-mode-map
  "RET" #'airborne-copy-keys
  "s" #'airborne-search-again
  "k" #'airborne-describe-key)

(define-derived-mode airborne-keys-mode special-mode "AirBorne keys"
  "Major mode for a list of AirBorne keys, one for each line."
  (setq-local revert-buffer-function #'ignore))

(defun airborne-copy-keys ()
  "Copy the key sequence of the current line, and show it."
  (interactive nil airborne-keys-mode airborne-guide-mode)
  (let ((keys (get-text-property (pos-bol) 'airborne-keys)))
    (unless keys
      (user-error "No keys on this line"))
    (kill-new keys)
    (message "%s" keys)))

(defun airborne-search-again (query)
  "Search QUERY among the keys of the aircraft of this buffer."
  (interactive (list (airborne--read-query airborne--aircraft))
               airborne-keys-mode airborne-guide-mode)
  (airborne-keys query airborne--aircraft))

(defun airborne--read-aircraft ()
  "Return the aircraft of the game, or ask for one with a prefix argument."
  (if current-prefix-arg
      (completing-read "Aircraft: " airborne-aircraft nil nil
                       nil nil (airborne--current-aircraft))
    (airborne--current-aircraft)))

(defun airborne--read-query (aircraft)
  "Read the words to search among the keys of AIRCRAFT."
  (read-string (format "%s keys, words to search (empty for all): " aircraft)
               nil 'airborne-keys-history))

;;;###autoload
(defun airborne-keys (query &optional aircraft)
  "Show the AirBorne keys whose description has all the words of QUERY.
The words can be in any order; an empty QUERY shows every key.  AIRCRAFT
is the aircraft chosen in the game, unless a prefix argument asks for it.

In the list, \\<airborne-keys-mode-map>\\[airborne-copy-keys] copies \
the keys of the line, \\[airborne-search-again] searches again."
  (interactive
   (let ((aircraft (airborne--read-aircraft)))
     (list (airborne--read-query aircraft) aircraft)))
  (let* ((aircraft (or aircraft (airborne--current-aircraft)))
         (language (airborne--language))
         (found (airborne--search query (airborne--entries aircraft language)
                                  language)))
    (unless found
      (user-error "No keys of %s for \"%s\"" aircraft query))
    (airborne--show-entries found aircraft)))

(defun airborne--show-entries (entries aircraft)
  "Show the list of ENTRIES, some keys of AIRCRAFT."
  (pop-to-buffer-same-window "*AirBorne keys*")
  (airborne-keys-mode)
  (setq airborne--aircraft aircraft)
  (let ((inhibit-read-only t))
    (erase-buffer)
    (dolist (entry entries)
      (insert (propertize (airborne--entry-line entry)
                          'airborne-keys (plist-get entry :keys))
              "\n")))
  (goto-char (point-min))
  (message "%s. %s"
           (if (cdr entries) (format "%d keys" (length entries)) "1 key")
           (airborne--entry-line (car entries))))

;;;; What a key does

(defun airborne--read-event (prompt)
  "Show PROMPT, read a key and return its event.
C-g is a key as the others, since the game uses it."
  (let ((inhibit-quit t)
        event)
    ;; Ignore the mouse and the changes of frame.
    (while (consp (setq event (if (display-graphic-p)
                                  ;; `read-key' does not tell TAB from C-i.
                                  (read-event prompt)
                                (read-key prompt)))))
    (setq quit-flag nil)
    (if (display-graphic-p)
        event
      ;; A text terminal does not tell them either: prefer the named keys.
      (pcase event
        (?\t 'tab) (?\r 'return) (?\e 'escape) (?\d 'backspace) (_ event)))))

(defun airborne--panel-entries (prefix entries)
  "Return the ENTRIES of the panel that the canonical key PREFIX opens.
If PREFIX is nil, return the entries of the keys that need no panel."
  (seq-filter (lambda (entry) (equal (plist-get entry :prefix-event) prefix))
              entries))

(defun airborne--key-lines (key entries)
  "Return the text for the canonical KEY in ENTRIES, or nil."
  (let ((found (seq-filter (lambda (entry) (equal (plist-get entry :event) key))
                           entries)))
    (and found (mapconcat #'airborne--entry-line found " "))))

;;;###autoload
(defun airborne-describe-key (&optional aircraft)
  "Read a key of AirBorne and show what it does.
Type the key as in the game, where the keys are positions on an American
keyboard: see `airborne-keyboard'.  After the key that opens a panel, type
a key of the panel, or \\`C-h' to list all its keys.  A key that does
nothing in the game ends the command.

AIRCRAFT is the one of the current list or guide, or the aircraft chosen in
the game, unless a prefix argument asks for it.

A text terminal cannot send many of these keys: use a graphical Emacs."
  (interactive (list (if (and airborne--aircraft (not current-prefix-arg))
                         airborne--aircraft
                       (airborne--read-aircraft))))
  (let* ((aircraft (or aircraft (airborne--current-aircraft)))
         (entries (airborne--entries aircraft (airborne--language)))
         (general (airborne--panel-entries nil entries))
         (prompt (format "Key of %s: " aircraft))
         panel done)
    (while (not done)
      (let* ((event (airborne--read-event prompt))
             (key (airborne--event-key event))
             (next (and key (airborne--panel-entries key entries))))
        (setq done t)
        (cond
         ((and panel (eql event help-char))
          (airborne--show-entries panel aircraft))
         ((and key (airborne--key-lines key (or panel general)))
          (message "%s" (airborne--key-lines key (or panel general))))
         (next
          (setq done nil
                panel next
                prompt (format "%s, %s. Key, or %s for the list: "
                               (plist-get (car next) :prefix)
                               (plist-get (car next) :panel)
                               (single-key-description help-char))))
         ((and key (plist-get (car panel) :display)
               (string-match-p "\\`\\(?:shift\\+\\)?.\\'" key))
          (message "Types a character on the display"))
         ((and panel key (airborne--key-lines key general))
          (message "%s This key does not depend on the panel."
                   (airborne--key-lines key general)))
         ((eql event ?\C-g)
          (keyboard-quit))
         (t
          (user-error "%s does nothing%s" (single-key-description event)
                      (if panel
                          (format " in %s" (plist-get (car panel) :panel))
                        ""))))))))

;;;; What to check

(defun airborne--step-keys (step entries language)
  "Return (PREFIX . TEXT) with the keys of STEP in ENTRIES, or nil.
STEP is (VERB . REGEXP), as in `airborne--checklists'.  TEXT is in LANGUAGE."
  (let* ((case-fold-search nil)
         (regexp (concat "\\`\\(?:" (cdr step) "\\)\\'"))
         (found (seq-filter (lambda (entry)
                              (string-match-p regexp
                                              (plist-get entry :english)))
                            entries))
         ;; The game can repeat a switch in a second panel.
         (prefix (plist-get (car found) :prefix)))
    (and found
         (cons prefix
               (concat (mapconcat
                        (lambda (entry) (plist-get entry :key))
                        (seq-filter (lambda (entry)
                                      (equal (plist-get entry :prefix) prefix))
                                    found)
                        ", ")
                       " " (airborne--text (car step) language))))))

(defun airborne--item-keys (item entries language)
  "Return the text in LANGUAGE with the keys of ITEM in ENTRIES, or nil.
ITEM is an element of a phase of `airborne--checklists'."
  (let ((text "") (last 'none))
    (dolist (step (cdr item))
      (pcase (airborne--step-keys step entries language)
        (`(,prefix . ,keys)
         (setq text (concat text
                            (cond ((eq last 'none) "")
                                  ((equal prefix last) ", ")
                                  (t "; "))
                            (and prefix (not (equal prefix last))
                                 (concat prefix
                                         (airborne--text ", then " language)))
                            keys)
               last prefix))))
    (and (not (string-empty-p text)) text)))

(defvar-keymap airborne-checklist-mode-map
  :doc "Keymap of `airborne-checklist-mode'."
  :parent airborne-keys-mode-map
  "SPC" #'airborne-checklist-done
  "c" #'airborne-checklist-change)

(define-derived-mode airborne-checklist-mode airborne-keys-mode
  "AirBorne checklist"
  "Major mode for the things to check in a phase of an AirBorne flight.")

(defun airborne-checklist-done ()
  "Mark the current line as done, or not done, and show the next one to do."
  (interactive nil airborne-checklist-mode)
  (let* ((inhibit-read-only t)
         (start (pos-bol))
         ;; The text that marks the lines done.
         (mark (get-text-property start 'airborne-mark))
         (done (get-text-property start 'airborne-done)))
    (unless mark
      (user-error "Nothing to check on this line"))
    (goto-char start)
    (if done
        (progn
          (delete-char (length mark))
          (put-text-property start (pos-eol) 'airborne-done nil)
          (message "To do. %s" (buffer-substring start (pos-eol))))
      (insert (apply #'propertize mark (text-properties-at start)))
      (put-text-property start (pos-eol) 'airborne-done t)
      (let ((next (or (airborne--next-to-do (pos-bol 2))
                      (airborne--next-to-do (point-min)))))
        (goto-char (or next start))
        (message "Done. %s" (if next
                                (buffer-substring next (pos-eol))
                              "The list is complete."))))))

(defun airborne--next-to-do (start)
  "Return the position of the first line not done from START, or nil."
  (save-excursion
    (goto-char start)
    (while (get-text-property (point) 'airborne-done)
      (forward-line 1))
    (and (not (eobp)) (point))))

(defun airborne--read-phase ()
  "Read a phase of `airborne--checklists', and return its English name."
  (let* ((language (airborne--language))
         (phases (mapcar (lambda (phase)
                           (cons (airborne--text (car phase) language)
                                 (car phase)))
                         airborne--checklists)))
    (cdr (assoc (completing-read "Phase of the flight: " phases nil t)
                phases))))

(defun airborne-checklist-change (phase)
  "Show the list of PHASE for the aircraft of this buffer."
  (interactive (list (airborne--read-phase)) airborne-checklist-mode)
  (airborne-checklist phase airborne--aircraft))

;;;###autoload
(defun airborne-checklist (phase &optional aircraft)
  "Show what to check in PHASE of the flight, with the keys of the aircraft.
From Lisp, PHASE is its English name.  AIRCRAFT is the aircraft chosen in
the game, unless a prefix argument asks for it.  The list does not know
the state of the aircraft.

\\<airborne-checklist-mode-map>\\[airborne-checklist-done] marks a line as \
done, \\[airborne-copy-keys] copies its keys, \
\\[airborne-checklist-change] shows another phase."
  (interactive
   (let ((aircraft (airborne--read-aircraft)))
     (list (airborne--read-phase) aircraft)))
  (let* ((aircraft (or aircraft (airborne--current-aircraft)))
         (language (airborne--language))
         (items (or (cdr (assoc phase airborne--checklists))
                    (user-error "No list for \"%s\"" phase)))
         (entries (airborne--entries aircraft language))
         (mark (concat (airborne--text "Done" language) ". ")))
    (pop-to-buffer-same-window "*AirBorne checklist*")
    (airborne-checklist-mode)
    (setq airborne--aircraft aircraft)
    (let ((inhibit-read-only t))
      (erase-buffer)
      (dolist (item items)
        (let ((keys (airborne--item-keys item entries language)))
          (insert (propertize
                   (format "%s: %s." (airborne--text (car item) language)
                           (or keys
                               (airborne--text
                                "keys not found for this aircraft" language)))
                   'airborne-mark mark 'airborne-keys keys)
                  "\n"))))
    (goto-char (point-min))
    (message "%s, %s. %s" (airborne--text phase language)
             (if (cdr items) (format "%d items" (length items)) "1 item")
             (buffer-substring (pos-bol) (pos-eol)))))

;;;; The guide

(declare-function org-cycle-overview "org-cycle")

(defvar-keymap airborne-guide-mode-map
  :doc "Keymap of `airborne-guide-mode'."
  "RET" #'airborne-copy-keys
  "s" #'airborne-search-again
  "k" #'airborne-describe-key
  "q" #'quit-window)

(define-derived-mode airborne-guide-mode org-mode "AirBorne guide"
  "Major mode for the guide to the AirBorne keys, in Org and read-only."
  (setq buffer-read-only t)
  (setq-local revert-buffer-function #'ignore))

(defun airborne--insert-guide (entries language)
  "Insert ENTRIES as Org text in LANGUAGE, with a heading for each panel.
The keys that need no panel come first."
  (dolist (group (seq-sort-by (lambda (group) (if (car group) 1 0)) #'<
                              (seq-group-by
                               (lambda (entry) (plist-get entry :prefix))
                               entries)))
    (let ((prefix (car group)))
      (insert (propertize (if prefix
                              (format "* %s: %s"
                                      (plist-get (cadr group) :panel) prefix)
                            (concat "* "
                                    (airborne--text "Without panel" language)))
                          'airborne-keys prefix)
              "\n"))
    (dolist (entry (cdr group))
      (insert (propertize (concat "- " (airborne--entry-line entry t))
                          'airborne-keys (plist-get entry :keys))
              "\n"))))

;;;###autoload
(defun airborne-guide (&optional aircraft)
  "Show all the AirBorne keys in a read-only Org buffer, by panel.
AIRCRAFT is the aircraft chosen in the game, unless a prefix argument
asks for it.  Only the headings are visible at first.

\\<airborne-guide-mode-map>\\[airborne-copy-keys] copies the keys of the \
line, \\[airborne-search-again] searches, \\[quit-window] leaves the guide."
  (interactive (list (airborne--read-aircraft)))
  (let* ((aircraft (or aircraft (airborne--current-aircraft)))
         (language (airborne--language))
         (entries (airborne--entries aircraft language)))
    (pop-to-buffer-same-window "*AirBorne guide*")
    (let ((inhibit-read-only t))
      (erase-buffer)
      (airborne--insert-guide entries language))
    (airborne-guide-mode)
    (setq airborne--aircraft aircraft)
    (org-cycle-overview)
    (goto-char (point-min))
    (message "%s guide, %d keys" aircraft (length entries))))

;;;; A random flight

(defconst airborne--requirements
  '(("A318" 1800 5000) ("A319" 1900 5500) ("A320" 2200 5000)
    ("A321" 2500 5000) ("A330" 2600 11000) ("A350" 2800 14000)
    ("A380" 3000 14000))
  "What a random flight needs, as (AIRCRAFT METRES KILOMETRES).
METRES is the length of the runways and KILOMETRES the longest distance.
They are prudent round figures, not data of the game.")

(defconst airborne--runway-width 45
  "Least width in metres of the runways of a random flight.")

(defconst airborne--durations
  '(("short, up to 2 hours" 300 1200)
    ("medium, from 2 to 5 hours" 1200 3700)
    ("long, over 5 hours" 3700 nil))
  "Durations of a random flight, as (NAME FROM TO), in kilometres.
If TO is nil, only the aircraft limits the distance.")

(defvar airborne--airports-cache nil
  "Airports read last, as ((FILE . TIME) . AIRPORTS).")

;; As for `airborne--cache'.
(setq airborne--airports-cache nil)

(defun airborne--decode-float (data position)
  "Return the little-endian single float at POSITION in the string DATA."
  (let* ((high (aref data (+ position 3)))
         (middle (aref data (+ position 2)))
         (exponent (logior (ash (logand high 127) 1) (ash middle -7)))
         (fraction (logior (ash (logand middle 127) 16)
                           (ash (aref data (1+ position)) 8)
                           (aref data position))))
    (if (zerop exponent)
        0.0
      (* (if (< high 128) 1 -1)
         (ldexp (+ 1 (/ fraction 8388608.0)) (- exponent 127))))))

(defun airborne--parse-airports (data)
  "Return the large airports with airline flights in the unibyte string DATA.
Each one is a plist with :code, :name, :city, :country, :latitude and
:longitude.  Signal an error if DATA is not in the format known here."
  ;; The magic number, the version, and the number of airports.  Each one
  ;; has code, name, type (2 is large), latitude, longitude, elevation after
  ;; a byte that tells if there is one, country, city, a byte for the
  ;; airline flights, and IATA code.  The runways follow, but the game itself
  ;; reads those.
  (unless (string-prefix-p "AIRBAPT\0\2\0\0\0" data)
    (error "Unknown format"))
  (let ((position 16)
        airports)
    (cl-flet ((byte () (prog1 (aref data position) (cl-incf position)))
              (text () (let ((length (aref data position)))
                         ;; Longer texts would have a length of two bytes.
                         (when (> length 127) (error "Unknown format"))
                         (prog1 (substring data (1+ position)
                                           (+ position 1 length))
                           (cl-incf position (1+ length))))))
      (dotimes (_ (logior (aref data 12) (ash (aref data 13) 8)
                          (ash (aref data 14) 16) (ash (aref data 15) 24)))
        (let* ((code (text)) (name (text)) (type (byte)) (place position)
               (_ (cl-incf position 8))
               (_ (pcase (byte)
                    (0) (1 (cl-incf position 4)) (_ (error "Unknown format"))))
               (country (text)) (city (text)) (airline (byte)))
          (text)
          (when (> airline 1) (error "Unknown format"))
          (when (and (= type 2) (= airline 1)
                     (string-match-p "\\`[A-Z]\\{4\\}\\'" code))
            (let ((latitude (airborne--decode-float data place))
                  (longitude (airborne--decode-float data (+ place 4))))
              (unless (and (<= -90 latitude 90) (<= -180 longitude 180))
                (error "Unknown format"))
              (push (list :code code
                          :name (decode-coding-string name 'utf-8)
                          :city (decode-coding-string city 'utf-8)
                          :country country
                          :latitude latitude :longitude longitude)
                    airports))))))
    (or (nreverse airports) (error "No airports"))))

(defun airborne--airports ()
  "Return the airports of the game fit for a random flight, reading them once."
  (let* ((file (expand-file-name airborne-airports-file))
         (identity (cons file (file-attribute-modification-time
                               (file-attributes file)))))
    (unless (file-readable-p file)
      (user-error "Cannot find the airports of AirBorne in %s" file))
    (unless (equal identity (car airborne--airports-cache))
      (setq airborne--airports-cache
            (cons identity
                  (condition-case nil
                      (airborne--parse-airports
                       (with-temp-buffer
                         (set-buffer-multibyte nil)
                         (insert-file-contents-literally file)
                         (buffer-string)))
                    (error
                     (user-error "This version of AirBorne keeps its airports \
in a format that airborne.el does not know"))))))
    (cdr airborne--airports-cache)))

(defun airborne--distance (from to)
  "Return the distance in kilometres between the airports FROM and TO."
  (let* ((from-latitude (degrees-to-radians (plist-get from :latitude)))
         (to-latitude (degrees-to-radians (plist-get to :latitude)))
         (longitudes (degrees-to-radians (- (plist-get to :longitude)
                                            (plist-get from :longitude))))
         (a (+ (expt (sin (/ (- to-latitude from-latitude) 2)) 2)
               (* (cos from-latitude) (cos to-latitude)
                  (expt (sin (/ longitudes 2)) 2)))))
    (* 12742 (asin (sqrt (min 1.0 a))))))

(defun airborne--longest-runway (airport ils)
  "Ask the game for the runways of AIRPORT, and return the length of the longest.
Count only the paved ones, wide enough and, if ILS is non-nil, with an ILS.
Return 0 if there are none."
  (with-temp-buffer
    ;; As in `airborne--ask-keys', the first arguments must stay these.
    (let ((coding-system-for-read 'utf-8-unix)
          (longest 0))
      (when (eql 0 (call-process airborne-program nil '(t nil) nil
                                 "airports" "show"
                                 (expand-file-name airborne-airports-file)
                                 (plist-get airport :code)))
        (goto-char (point-min))
        (while (re-search-forward
                "^  \\S-+ +\\([0-9]+\\) × \\([0-9]+\\) m, \\([^,\n]*\\).*\n\
\\(\\(?:    .*\n?\\)*\\)"
                nil t)
          (let ((metres (string-to-number (match-string 1)))
                (width (string-to-number (match-string 2)))
                (surface (match-string 3))
                (ends (match-string 4))
                (case-fold-search t))
            (when (and (>= width airborne--runway-width)
                       (string-match-p "asp\\|con\\|bit\\|pem\\|paved\\|hard"
                                       surface)
                       (or (not ils) (string-search " ILS " ends)))
              (setq longest (max longest metres))))))
      longest)))

(defun airborne--visited ()
  "Return the codes of the airports in the logbook of the game.
They are those of the departures, and of the destinations with a landing."
  (let ((logbook (airborne--read-json airborne-logbook-file))
        codes)
    (ignore-errors
      (seq-doseq (flight (gethash "Flights" logbook))
        (let ((sectors (gethash "sectors" flight)))
          (seq-doseq (leg (if (and (vectorp sectors) (length> sectors 0))
                              sectors
                            (list flight)))
            (push (gethash "from" leg) codes)
            (when (> (gethash "landings" leg 0) 0)
              (push (gethash "to" leg) codes))))))
    codes))

(defun airborne--shuffle (list)
  "Return the elements of LIST in random order."
  (mapcar #'cdr (sort (mapcar (lambda (element) (cons (random) element)) list)
                      (lambda (a b) (< (car a) (car b))))))

(defun airborne--draw-flight (aircraft duration departure)
  "Draw a flight for AIRCRAFT, as a plist, or return nil if there is none.
DURATION is a name in `airborne--durations'.  DEPARTURE is an airport, or
nil to draw it too.  The plist has :from, :to, :distance, :runway, the length
of the runway at the destination, and :new, non-nil if the logbook has no
landing there."
  (pcase-let* ((`(,_ ,metres ,range)
                (or (seq-find (lambda (row) (string-search (car row) aircraft))
                              airborne--requirements)
                    (user-error "No random flights for %s: \
choose another aircraft with a prefix argument" aircraft)))
               (`(,_ ,least ,most)
                (or (assoc duration airborne--durations)
                    (user-error "No duration \"%s\"" duration)))
               (most (min range (or most range)))
               (airports (airborne--airports))
               (visited (airborne--visited)))
    (catch 'flight
      (dolist (from (if departure
                        (list departure)
                      (seq-take (airborne--shuffle airports) 50)))
        (when (or departure
                  (>= (airborne--longest-runway from nil) metres))
          (let* ((near (seq-filter
                        (lambda (to)
                          (<= least (airborne--distance from to) most))
                        airports))
                 (old (lambda (to) (member (plist-get to :code) visited))))
            ;; Asking for the runways takes time: do not ask for all.
            (dolist (to (seq-take
                         (append (airborne--shuffle (seq-remove old near))
                                 (airborne--shuffle (seq-filter old near)))
                         100))
              (let ((runway (airborne--longest-runway to t)))
                (when (>= runway metres)
                  (throw 'flight
                         (list :from from :to to :runway runway
                               :distance (airborne--distance from to)
                               :new (not (funcall old to))))))))))
      nil)))

(defun airborne--airport-name (airport)
  "Return the name of AIRPORT, with its city and the code of its country."
  (let ((name (plist-get airport :name))
        (city (plist-get airport :city)))
    (string-join (append (list name)
                         (unless (string-search city name) (list city))
                         (list (plist-get airport :country)))
                 ", ")))

(defun airborne--insert-flight (flight aircraft language)
  "Insert the lines that describe FLIGHT with AIRCRAFT in LANGUAGE.
FLIGHT is as in `airborne--draw-flight'."
  (let* ((from (plist-get flight :from))
         (to (plist-get flight :to))
         (distance (plist-get flight :distance))
         ;; Half an hour more than in cruise, rounded to ten minutes.
         (minutes (* 10 (round (+ 30 (* 60 (/ distance 830.0))) 10))))
    (cl-flet ((line (codes text &rest arguments)
                (insert (propertize (apply #'format
                                           (airborne--text text language)
                                           arguments)
                                    'airborne-keys codes))))
      (line (plist-get from :code) "Departure: %s. %s."
            (plist-get from :code) (airborne--airport-name from))
      (insert "\n")
      (line (plist-get to :code) "Destination: %s. %s."
            (plist-get to :code) (airborne--airport-name to))
      (when (plist-get flight :new)
        (line (plist-get to :code) " You have never landed there."))
      (insert " ")
      (line (plist-get to :code) "Runway with ILS: %d metres."
            (plist-get flight :runway))
      (insert "\n")
      (line (concat (plist-get from :code) " " (plist-get to :code))
            "Distance: %d kilometres, about %d h %02d min, with %s."
            (round distance) (/ minutes 60) (% minutes 60) aircraft)
      (insert "\n"))))

(defvar-local airborne--flight nil
  "Arguments of `airborne-random-flight' for the current buffer.")

(defvar-keymap airborne-flight-mode-map
  :doc "Keymap of `airborne-flight-mode'."
  :parent airborne-keys-mode-map
  "g" #'airborne-flight-again)

(define-derived-mode airborne-flight-mode airborne-keys-mode "AirBorne flight"
  "Major mode for a random AirBorne flight.")

(defun airborne-flight-again ()
  "Draw another flight, with the same choices."
  (interactive nil airborne-flight-mode)
  (apply #'airborne-random-flight airborne--flight))

(defun airborne--read-departure ()
  "Read a departure and return its code, or nil for a random one."
  (let* ((completion-ignore-case t)
         (choices (mapcar (lambda (airport)
                            (cons (format "%s, %s" (plist-get airport :code)
                                          (airborne--airport-name airport))
                                  (plist-get airport :code)))
                          (airborne--airports)))
         (answer (completing-read "Departure (empty for a random one): "
                                  (cons '("random") choices) nil t
                                  nil nil "random")))
    (cdr (assoc answer choices))))

;;;###autoload
(defun airborne-random-flight (duration &optional aircraft departure)
  "Draw a flight between two large airports, fit for the aircraft.
DURATION is a name in `airborne--durations'.  The runways are long enough,
the destination has an ILS and, if possible, you have never landed there.
AIRCRAFT is the aircraft chosen in the game.  A prefix argument asks for
another one, and for DEPARTURE, the code of an airport, which is otherwise
random; its runways are then not checked.

This command does not change the settings of the game.  In its buffer,
\\<airborne-flight-mode-map>\\[airborne-copy-keys] copies the code of the \
airport on the line, \\[airborne-flight-again] draws another flight."
  (interactive
   (let ((aircraft (airborne--read-aircraft))
         (departure (and current-prefix-arg (airborne--read-departure)))
         (completion-ignore-case t))
     (list (completing-read "Duration: " airborne--durations nil t
                            nil nil (caar airborne--durations))
           aircraft departure)))
  (unless (file-executable-p airborne-program)
    (user-error "Cannot find AirBorne in %s" airborne-program))
  (let* ((aircraft (or aircraft (airborne--current-aircraft)))
         (from (and departure
                    (or (seq-find (lambda (airport)
                                    (equal (plist-get airport :code) departure))
                                  (airborne--airports))
                        (user-error "No large airport \"%s\"" departure))))
         (flight (or (airborne--draw-flight aircraft duration from)
                     (user-error "No flight found for %s" aircraft)))
         (language (airborne--language)))
    (pop-to-buffer-same-window "*AirBorne flight*")
    (airborne-flight-mode)
    (setq airborne--aircraft aircraft
          airborne--flight (list duration aircraft departure))
    (let ((inhibit-read-only t))
      (erase-buffer)
      (airborne--insert-flight flight aircraft language))
    (goto-char (point-min))
    (message "%s" (string-join (split-string (buffer-substring-no-properties
                                              (point-min) (point-max))
                                             "\n" t)
                               " "))))

(provide 'airborne)

;;; airborne.el ends here
