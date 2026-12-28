#!/bin/sh
# Builds this kernel the way postmarketOS builds linux-postmarketos-qcom-sdm670 7.3.7-r2
# (pmaports commit 9b7d7f86 at gitlab.nura.eco): its settings, Alpine's clang and Rust,
# cross-compiled for arm64. Run it in Alpine, in a copy without .git: git would add
# "-g<commit>" to the version name, and the phone's drivers would not match.
#   sh pmos/build.sh camera   only the camera driver: out/qcom-camss.ko
#   sh pmos/build.sh video    only the video chip's decoder driver: out/venus-dec.ko
#   sh pmos/build.sh kernel   everything, like postmarketOS
set -eu
what=${1:-kernel}
make="make ARCH=arm64 LLVM=1 -j$(nproc)"
apk add --no-cache -q bc bison clang diffutils elfutils-dev findutils flex gzip kmod linux-headers lld \
	llvm make openssl openssl-dev pahole perl python3 rust rust-bindgen rust-src rustfmt zstd
clang --version | head -n 1
cp pmos/config-postmarketos-qcom-sdm670.aarch64 .config
$make olddefconfig
echo "Settings this toolchain changed:"
python3 scripts/diffconfig pmos/config-postmarketos-qcom-sdm670.aarch64 .config
release=$($make -s kernelrelease)
[ "$release" = 7.3.7-sdm670 ] || { echo "The version name is $release, not 7.3.7-sdm670."; exit 1; }
mkdir -p out
case $what in
	camera) drivers=camss/qcom-camss ;;
	video) drivers=venus/venus-dec ;;
	kernel) drivers="camss/qcom-camss venus/venus-dec" ;;
	*) echo "camera, video or kernel?"; exit 1 ;;
esac
if [ "$what" != kernel ]; then
	$make modules_prepare
	$make M=drivers/media/platform/qcom/${drivers%/*} KBUILD_MODPOST_WARN=1 modules
else
	$make KBUILD_BUILD_VERSION=3-postmarketos-qcom-sdm670
	cp arch/arm64/boot/vmlinuz arch/arm64/boot/vmlinuz.efi System.map \
		arch/arm64/boot/dts/qcom/sdm670-google-bonito-sdc.dtb out/
fi
for driver in $drivers; do
	ko=out/${driver#*/}.ko
	# A driver's type information (BTF) must match the running kernel exactly or it is refused: leave it out.
	llvm-objcopy --remove-section=.BTF drivers/media/platform/qcom/$driver.ko $ko
	magic=$(modinfo -F vermagic $ko)
	echo "$ko made for: $magic"
	case "$magic" in "7.3.7-sdm670 "*) ;; *) echo "That is not the phone's kernel."; exit 1 ;; esac
done
cp .config out/config
cd out && sha256sum * > SHA256SUMS && cat SHA256SUMS
