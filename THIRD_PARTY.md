# Third-party notices

Kronidas is built on [Blood](https://blood-lang.org/) and links its standard library and its `ui`,
`ui.terminal`, `ui.tokens`, `vt`, `pty`, `toml` and `walk` packages. The font lookup and cell
measuring in `src/main.blood` are adapted from Blood's `bterm` app. Blood's license:

```text
MIT License

Copyright (c) 2026 Anomaly

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

The Linux download also carries `libwgpu_native.so` from
[wgpu-native](https://github.com/gfx-rs/wgpu-native) v29.0.1.1, unchanged, under its MIT license:

```text
MIT License

Copyright (c) 2021 The gfx-rs developers

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

The Windows download also carries `conpty.dll` and `OpenConsole.exe` from
[Microsoft.Windows.Console.ConPTY](https://www.nuget.org/packages/Microsoft.Windows.Console.ConPTY)
1.25.261218001, unchanged, and `kronidas.exe` is linked with `vendor/conpty/conpty.lib` (x64) or
`vendor/conpty/arm64/conpty.lib` (ARM64) from the same package. They are part of
[Windows Terminal](https://github.com/microsoft/terminal) v1.25.3521.0. What
Microsoft used from others is listed in its `NOTICE.md`, which the download has as `CONSOLE-NOTICES.md`.
Its MIT license:

```text
Copyright (c) Microsoft Corporation. All rights reserved.

MIT License

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED *AS IS*, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

The Windows downloads also carry `vcruntime140.dll` for their architecture, a part of Microsoft's Visual
C++ runtime, unchanged. It comes from the `VC\Redist\MSVC` folder of the Visual Studio that built the
download, and its version is in the properties of the file. It belongs to Microsoft Corporation and
**is not under the MIT license of Kronidas**. It is there under Microsoft's
[license terms for Visual Studio](https://visualstudio.microsoft.com/license-terms/), which let programs
carry the files of [Microsoft's list](https://learn.microsoft.com/en-us/visualstudio/releases/2026/redistribution).
For Visual Studio 2026 they are [these](https://visualstudio.microsoft.com/license-terms/vs2026-ga-pro-enterprise/).

Whoever uses this download or passes it on must keep to those terms for that file. Among other things,
they do not allow changing it, removing Microsoft's notices from it or, with few exceptions, reverse
engineering it. The terms of the rest of the download are in `LICENSE`, in this file and in the notices
files beside it.
