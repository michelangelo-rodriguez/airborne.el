# airborne.el

Keys, checklists and random flights for the [AirBorne](https://app-suite.eu/airborne/help/)
flight simulator, in Emacs.

AirBorne is played with the keyboard and by ear, and most of its keys work only
after the key that opens their panel. This package answers "which key was it?"
with the whole sequence, for the aircraft you are flying:

    Left tank pump 1, off: Ctrl+Shift+7, then Ctrl+Q. Fuel.

Everything is plain text, one item per line, to suit speech and braille.

This is an independent project, not part of AirBorne.

## Requirements

- Emacs 29.1 or later. The package was tested only with a development version of
  Emacs 32.
- AirBorne. The package was tested on GNU/Linux, with AirBorne 1.0.1 beta 14. It
  expects the program in `/usr/lib/airborne/Airborne` and its files in
  `~/.config/airborne/`. If yours are elsewhere, set `airborne-program`,
  `airborne-settings-file`, `airborne-translations-directory`,
  `airborne-airports-file` and `airborne-logbook-file`.

The package never starts a flight or changes the settings of the game: it only
asks the game to print its keys and the runways of its airports.

## Installation

```sh
git clone https://github.com/michelangelo-rodriguez/airborne.el ~/src/airborne.el
```

Then add these lines to your init file, usually `~/.emacs.d/init.el`, and restart
Emacs:

```elisp
(add-to-list 'load-path "~/src/airborne.el")
(autoload 'airborne-keys "airborne" nil t)
(autoload 'airborne-describe-key "airborne" nil t)
(autoload 'airborne-guide "airborne" nil t)
(autoload 'airborne-checklist "airborne" nil t)
(autoload 'airborne-random-flight "airborne" nil t)
(autoload 'airborne-set-language "airborne" nil t)
```

To update the package, run `git pull` in `~/src/airborne.el` and restart Emacs.

## Commands

In Emacs notation, `M-x` is Alt+X, `C-u` is Ctrl+U, `C-h` is Ctrl+H, `RET` is
Enter, `TAB` is Tab and `SPC` is the space bar. To run a command, press `M-x`,
type its name and press Enter.

- `M-x airborne-keys` searches the keys. Type some words, in any order and in the
  language of the keys (see [Languages](#languages)): in English, "pump off"
  finds the keys that turn the pumps off. Without words it shows every key.
- `M-x airborne-describe-key` reads a key and tells you what it does, like
  `C-h k` in Emacs. After the key that opens a panel, type a key of the panel, or
  `C-h` for the list of its keys. Use it in a graphical Emacs: a text terminal
  cannot send many of the keys, such as Ctrl+1. The other commands also work in a
  terminal.
- `M-x airborne-guide` shows all the keys in a read-only Org buffer, with a
  heading for each panel. `TAB` opens a heading.
- `M-x airborne-checklist` shows what to check in one of seven phases of the
  flight, from before engine start to the stand, with the keys that read or
  change each thing. It is a reminder: it does not know the state of the
  aircraft, and does not replace the checklists of the game.
- `M-x airborne-random-flight` asks for a duration and draws a departure and a
  destination: see [Random flights](#random-flights).
- `M-x airborne-set-language` chooses the language, and saves the choice.

The commands that need an aircraft use the one chosen in the settings of the
game, or the A320 if those settings cannot be read. To choose another one, press
`C-u` before `M-x`. The supported aircraft are the A318, A319, A320, A321, A330,
A350 and A380: the game has no list of keys for the others.

In the buffers that these commands open, `RET` copies the keys of the line, `s`
searches, `k` describes a key of the same aircraft and `q` quits. In a checklist,
`SPC` marks a line as done and goes to the next one to do, or removes the mark
from a line already done, and `c` changes phase.

## Random flights

`M-x airborne-random-flight` draws a flight that suits the aircraft:

- both airports are large and have airline flights;
- the runways are paved, at least 45 metres wide and long enough;
- the destination has an ILS on such a runway;
- the distance suits the duration you chose and the range of the aircraft;
- if possible, you have never landed at the destination, according to the logbook
  of the game.

The lengths and the ranges are prudent round figures in `airborne--requirements`,
not a flight plan. The command does not look at the weather, the fuel or the
weight.

With `C-u` it also asks for the departure. Its runways are not checked, since you
chose it.

In the buffer of the flight, `RET` copies the code of the airport on the line, or
both codes on the line of the distance, and `g` draws another flight. The command
does not enter the flight in the game: type the codes there yourself.

The airports come from a file of the game whose format is not documented. If a new
version changes it, the command stops with a message; please open an issue.

## Languages

The prompts and the messages are in English. The keys, the checklists and the
random flights follow `airborne-language`:

- `locale`, the default, is the language of the system;
- a code such as `"it"` is that language.

If the game does not support the language, the package uses English. Most names
and descriptions of the keys come from the translations of the game, so some of
them can still be in English.

The checklists, the random flights and the descriptions of the MCDU and MFD keys
are part of this package. They are in English and Italian; with any other
language they appear in English. To add a language, copy the Italian list in
`airborne--texts`, in `airborne.el`, change its language code and translate it.
`make test` reports anything that is missing.

## Keyboards

The names of the keys in the game refer to positions on an American keyboard: its
semicolon is the key to the right of L, which is "ò" on an Italian keyboard. Set
`airborne-keyboard` to the keyboard you have:

- `"us"`, American;
- `"gb"`, British;
- `"de"`, German;
- `"it"`, Italian;
- `"pt"`, Portuguese;
- `"es"`, Spanish.

By default the package chooses it from the locale of the system, such as `it_IT`,
and uses the American one if it does not know the keyboard for that locale.
Letters are always taken as the letters you type.

To give a key another name, add it to `airborne-key-names`, with its English name
in the game:

```elisp
(setq airborne-key-names '(("Backspace" . "Delete back")))
```

## Settings

To change a setting, run one of the commands once, so that the package is loaded,
then use `M-x customize-group RET airborne RET`. You can also use `setq` in your
init file, as in the example under [Keyboards](#keyboards).

## Help

Run one of the commands once, so that the package is loaded. Then `C-h f`
followed by the name of a command describes it, and `C-h v` does the same for a
setting.

To report a problem, open an
[issue](https://github.com/michelangelo-rodriguez/airborne.el/issues) with the
versions of Emacs and AirBorne, the aircraft and the message you received.

## Development

`make test` runs the tests in an isolated Emacs, with a script in place of the
game. `make compile` checks that the code compiles without warnings.

## License

GNU General Public License, version 3 or later. See [LICENSE](LICENSE).
