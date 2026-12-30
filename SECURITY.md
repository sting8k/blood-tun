# Security

**Reporting:** use "Report a vulnerability" on this repository's Security tab. That stays private
until there is a fix. Please do not open a public issue.

**Supported:** the latest tag and `main`. Blood itself is pre-alpha (`0.0.x`), so fixes are not
carried back to older versions.

**Not a vulnerability here,** since the README describes it:

- Code with `needs { blood_tun.Kernel }` or `needs { blood_tun.Sys }` opening any path or using any file
  descriptor, whatever its `caps` say. That is what `allow_ffi: true` grants.
- Needing root on macOS or `CAP_NET_ADMIN` on Linux: the system asks for it.
- Systems other than macOS and Linux.
