//
//  NotesTutorial.swift
//  boringNotch
//
//  The text of the tutorial note. It is created on a fresh install and can be
//  added again from the notes menu. Keep it in sync with the notes features.
//

enum NotesTutorial {
    static let text = #"""
    # Welcome to Notes

    A scratchpad that floats above everything. Every note is a plain Markdown file, saved automatically.

    ## Open and close
    - Press **⌥⌘N** anywhere to show or hide this window (change it in Settings → Shortcuts)
    - Press **Esc** to hide it
    - Or open the **Notes** tab in the notch to see your list, then click a note (or **Open**)
    - Drag the window anywhere and resize it. It remembers where you left it

    ## Formatting as you type
    Markdown is styled live, and the characters stay in the file.

    - `# Heading` up to `###### Heading` for headings
    - **bold** with `**double stars**`, *italic* with `*single stars*`, ~~strikethrough~~ with `~~tildes~~`
    - `inline code` with backticks
    - [a link](https://example.com) with `[text](url)`
    > A quote starts with `>`

    1. Numbered lists continue when you press Return
    2. Press Return on an empty item to end the list

    ## Checklists
    Click a box to tick it. Press Return to add the next item.

    - [x] Open the notes window
    - [ ] Tick this box by clicking it
    - [ ] Add your own item below and press Return

    ## Code blocks
    Wrap code in three backticks, with the language after the opening fence.

    ```swift
    // Keywords, strings, numbers and comments get colors
    func greet(name: String) -> String {
        let count = 3
        return "Hello, \(name)! x\(count)"
    }
    ```

    ## Organizing notes
    - **Hide the sidebar:** the sidebar button at the bottom left of the window, or `⌘\`, for a distraction-free editor. It remembers your choice, and a new-note button stays handy while it's hidden
    - **New note:** the pencil button in the sidebar
    - **Search:** type in the search field to look inside every note
    - **Pin:** pinned notes stay at the top of the list (pin button, bottom right)
    - **Favorite:** star a note, then use the star at the top of the sidebar to show only favorites
    - **More:** the ••• menu or right-click a note to duplicate, copy as Markdown, export as a `.md` file or delete it

    ## Sharing and exporting
    - **••• → Share via AirDrop…** sends the note as a file to a nearby Mac or iPhone
    - **••• → Export…** saves it wherever you choose
    - Both let you change the file name and extension. The default is the note's title plus `.md`, and you can change the default extension in Settings → Notes → Files

    ## Footer
    The bottom bar shows words, characters and reading time for the open note.

    ## Settings → Notes
    - Turn the feature, the notch button and the Notes tab on or off
    - Change opacity, font size and monospaced font
    - **Auto-size** makes the window grow and shrink to fit the note

    ## Where notes live
    In `Application Support/boringNotch/Notes`, one `.md` file per note. Pinned and favorite flags are kept in `meta.json` beside them. Nothing leaves your Mac.

    You can delete this note whenever you like. Add it back from the ••• menu with **Add Tutorial Note**.
    """#
}
