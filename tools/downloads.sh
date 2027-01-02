# What build.yml downloads, and the SHA-256 sums. They are not in build.yml because a version that is finished
# later is built with the build.yml of that day, and has to get what its own commit names.
blood=https://github.com/anomalyco/blood/releases/download/v0.0.24/blood-0.0.24
blood_windows_sum=4ccd1918b849cb54553112a2b00e8241a4e9b2b5f195dd6adef20937a86e1ab2
blood_linux_x64_sum=e17a873659d8efbc8b772a50fdfda5d4caa34918f03d69b7bbc519028aceda94
blood_linux_arm64_sum=668b100fa33ad18a6ecd06977bf758c0c24eccdcdf2ea8f813d37d83c7f483d9

wgpu=https://github.com/gfx-rs/wgpu-native/releases/download/v29.0.1.1
wgpu_x64_sum=95a4d90c071005a98d03eab348beaa6b07e16eb00d1dcdb9f8348f75eb97ec5a
wgpu_arm64_sum=015fcdf1dbae82e614a783cc38017e5399ae0927a889fe9b69c9b664bc61b47a

# The program is linked against vendor/conpty/conpty.lib, so both have to be the same version.
console=https://www.nuget.org/api/v2/package/Microsoft.Windows.Console.ConPTY/1.25.261218001
console_sum=86e2d70f26646b6d717471d31d3c66651de9c2d96fd3e893a798e1682c9054ed
console_notice=https://raw.githubusercontent.com/microsoft/terminal/v1.25.3521.0/NOTICE.md
console_notice_sum=e7fbaadee6ab20c28b87730a510ee5f5815d8fb4bd88d1d54d282dc2a74c0726
