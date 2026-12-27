# LÖVE runtime goes here

The launcher runs `bin/love` when it exists. To bundle a runtime, copy these
from a LÖVE app on a muOS 2606 device (for example
`/opt/muos/share/application/2048 Plus/.game/bin/`; muOS 2612 no longer has such
a self-contained copy):

```
bin/love
bin/libs.aarch64/*.so
```

This is optional. These binaries aren't committed to the repo. If `bin/love`
is missing, the launcher uses the runtime muOS ships: `/opt/muos/share/runtime/love`
(2612) or `/opt/muos/share/application/2048 Plus/.game/bin` (2606), then a `love`
on `PATH`.
A runtime you copied here is kept when the app updates itself.

muOS refuses archives that contain symlinks, so copy real files (the
packaging script's `zip -r` stores symlink targets as files).
