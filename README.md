it embeds luajit, so provision scripts can be written in lua.
one more cool thing is that tr069 RPC methods can be called natively in lua, meaning calling `setParameterValues` will yield the control over to zig and it will write the xml for rpc to the active tcp connection of that session.

> in progress, feature requests are welcome.
