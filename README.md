# FNTD Macro library

Shared macros for the FNTD Macro app (Five Nights TD Legacy).

## How the app uses this

The app's Community tab reads `index.txt` and downloads files from `macros/`.

## Adding a macro

1. Get the person's exported `.fntd` file.
2. Import it in your own app and try it before listing it.
3. Put the file in `macros/`.
   Optional: add a picture of its units as `previews/<same name>.png` (unit cards side by side). The app shows it in the list.
4. Add one line to `index.txt`:

   `stage|title|author|difficulty|file|note|suggested`

   The last part is optional. With the word `suggested` the macro also shows in the app's Suggested macros panel on the Main tab (one per stage). For those, list the units and their traits in the note.

5. Commit. It shows up in everyone's app the next time they press Refresh.

Do not use the `|` character inside a title or note.
