# EasyTier strict direct runtime

Sunshine and Moonlight VPlus use this patched EasyTier runtime for connections
authorized by GameStream pairing. The discovery node exchanges connection
information. The strict data policy requires a direct authenticated data path.

The source is pinned to EasyTier commit
`0e5b90b1033237cb314c68d2a1424338e909af06`. The shared patch is the recovered
strict-data v1 preview source. The preparation script verifies the Git trees
before and after that patch, then applies the shared UDP probe scheduling,
STUN candidate gathering, NAT classification, and UDP port-forward buffer
patches before the target-specific patch. Builds use Rust 1.95.0 and the
upstream Cargo lockfile.

- The Windows target disables fake TCP and the optional UDP broadcast relay.
  It uses Windows interface enumeration and the official, signed Wintun DLL.
  Build it from a Visual Studio x64 developer PowerShell with
  `./strict-easytier/build-windows.ps1 -Workspace <new-directory>`.
- The Android target builds one ARM64 core as `libeasytier_ffi.so`. It
  preserves the manual JNI bridge's C ABI and also exports the strict JNI
  methods. The manual VPN and strict direct streams each own their instance
  manager, and the strict manager accepts only encrypted v1 direct sessions
  without a TUN or data relay. Manual status snapshots retain the original
  serde JSON layout, generated from the same protobuf schema.

Publish each binary alongside the corresponding source archive produced by the
build. The EasyTier source and modifications in these patches are under
LGPL-3.0. The licensed Wintun binary is covered by its license in the Windows
bundle. Downstream releases pin the binary SHA-256 from the approved build.
