/// The note a new user finds on first launch. Keep it in step with what the app can do.
enum Onboarding {
    static let title = "Onboarding"
    static let text = #"""
        Welcome to Pennant! Scroll down to see everything.

        #### New note
        - Click the Pennant logo in the menu bar, then **New Note**
        - Or press `⌘N` while Pennant is the active app

        #### Fold and move
        - Click the title bar to fold me, and my strip to open me
        - Point at a folded strip to see its title
        - Drag the title bar to move me along the edge

        #### Write
        Type Markdown and it is styled as you go. Click a styled piece to edit it.
        - `**bold**` is **bold**
        - `*italic*` is *italic*
        - `# Title` makes a heading
        - `- item` makes a list
        - `$x^2$` is $x^2$
        - [ ] `- [ ]` makes a box you can tick

        #### Draw and colour
        - The pencil lets you draw anywhere. `Esc` goes back to typing
        - The palette changes my colour, or turns me into a house banner

        #### Menu bar
        Click the Pennant logo for:
        - **New Note**
        - **Stick Notes To**: left, right, both sides or top
        - **Quit Pennant**

        #### Settings
        Click Pennant in the Dock, then press `⌘,`
        - Choose the screen edge
        - Turn **Open Pennant at login** on or off

        #### Delete
        Right-click the title bar, then **Delete Note**. Try it on me when you are done!
        """#
}
