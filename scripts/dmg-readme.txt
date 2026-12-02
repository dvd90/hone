HONE: INSTALL

1. Drag "Hone" onto the Applications folder.

2. Open it from Applications. If macOS blocks it (a build that is
   not notarized by Apple), run this once in Terminal, then open it again:
   xattr -dr com.apple.quarantine "/Applications/Hone.app"

3. Pick how it talks to an AI: Hone > Settings (Cmd+,) > Provider.
   The default is your Claude subscription through Claude Code
   (install it and run `claude` once to log in).

4. To read and replace selected text in other apps, allow
   Hone in System Settings > Privacy & Security > Accessibility.

Use it: select text anywhere, press Control+Option+Space, pick an action.
