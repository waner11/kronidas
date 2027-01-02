Kronidas for Windows x64 (`kronidas-windows-x64.zip`), for Linux x86-64 (`kronidas-linux-x64.tar.gz`) and for Linux aarch64 (`kronidas-linux-arm64.tar.gz`).

### Windows may warn the first time

The Windows program is not signed. If Windows warns, choose **More info**, then **Run anyway**. Smart App Control in Windows 11, where it is on, can block the program with no such choice.

### Check a download

`SHA256SUMS.txt` has the SHA-256 sum of each package. Put it in the same folder as the package and run one of these there. They tell you that the file is the one published here; they do not take the warning of Windows away.

On Windows, in PowerShell, this prints the line of the package, or nothing if the file is not the same:

```powershell
Select-String (Get-FileHash kronidas-windows-x64.zip).Hash SHA256SUMS.txt
```

On Linux, with either package, this prints its name and `OK`:

```sh
sha256sum -c --ignore-missing SHA256SUMS.txt
```
