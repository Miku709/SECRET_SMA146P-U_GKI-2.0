# SM-A146P GKI 2.0 kernel

The kernel is built with the reference repository's direct `make` flow in
`scripts/build_ksu.sh`; `build_kernel.sh` is a convenience entry point. The
workflow prepares AOSP Clang and build dependencies, integrates one root
manager, merges the device and manager configuration fragments, verifies the
result, compiles the arm64 `Image`, and packages it with AnyKernel3.

Run **Build SM-A146P kernel** from GitHub Actions and choose KernelSU-Next
(`ksun`), FinaSU, SukiSU-Nova, KazeSU, BakaSU, or `all`. The supported
additional configurations are the `performance_profile` selection and
DroidSpaces. The workflow defaults to both DroidSpaces and `performance_profile`
(`performance`) enabled. Select `balanced` or `none` to omit
`scripts/configs/performance.config`.

For a local build, install the workflow's build dependencies and AOSP Clang,
then run:

```sh
KSU=next CLANG_DIR="$HOME/clang" \
  PERFORMANCE_PROFILE=performance DROIDSPACES_ENABLED=true ./build_kernel.sh
```

The build produces `out/dist/Image`, the final kernel configuration and
release metadata. GitHub Actions additionally uploads one root-flavor-specific
AnyKernel ZIP and a build manifest per selected flavor.
