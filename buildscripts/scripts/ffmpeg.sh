#!/bin/bash -e

. ../../include/path.sh

if [ "$1" == "build" ]; then
	true
elif [ "$1" == "clean" ]; then
	rm -rf _build$ndk_suffix
	exit 0
else
	exit 255
fi

mkdir -p _build$ndk_suffix
cd _build$ndk_suffix

cpu=armv7-a
[[ "$ndk_triple" == "aarch64"* ]] && cpu=armv8-a
[[ "$ndk_triple" == "x86_64"* ]] && cpu=generic
[[ "$ndk_triple" == "i686"* ]] && cpu="i686 --disable-asm"

cpuflags=
[[ "$ndk_triple" == "arm"* ]] && cpuflags="$cpuflags -mfpu=neon -mcpu=cortex-a8"

args=(
	--target-os=android --enable-cross-compile
	--cross-prefix=$ndk_triple- --cc=$CC --pkg-config=pkg-config --nm=llvm-nm
	--arch=${ndk_triple%%-*} --cpu=$cpu
	--extra-cflags="-I$prefix_dir/include $cpuflags" --extra-ldflags="-L$prefix_dir/lib"

	--enable-{jni,mediacodec,mbedtls,libdav1d,libxml2} --disable-vulkan
	--disable-static --enable-shared --enable-{gpl,version3}

	# Give this ffmpeg library names of its own.
	#
	# The app also ships ffmpeg-kit, which carries a full ffmpeg built from
	# these same buildscripts. Android has no versioned sonames, so two
	# libavcodec.so cannot coexist and whichever one the APK packages is the
	# one mpv loads - which until now was ffmpeg-kit's, making any patch to
	# this ffmpeg invisible at runtime. --build-suffix is ffmpeg's own
	# mechanism for this: the libraries become libavcodec_mpv.so and so on,
	# with sonames to match, so mpv links the ffmpeg built here and ffmpeg-kit
	# keeps its own. Nothing is decided by packaging order any more.
	--build-suffix=_mpv

	# disable unneeded parts
	--disable-{stripping,doc,programs}
	# to keep the build lean we disable some feature quite aggressively:
	# - devices: no practical use on Android
	--disable-{encoders,devices}
	# useful to taking screenshots
	--enable-encoder=mjpeg,png
)
../configure "${args[@]}"

make -j$cores
make DESTDIR="$prefix_dir" install

# --build-suffix also renames the pkg-config files, so ffmpeg installs
# libavcodec_mpv.pc and nothing called libavcodec.pc. mpv's meson asks
# pkg-config for the plain names, so give it those, pointing at the suffixed
# libraries (the generated Libs line already reads -lavcodec_mpv).
#
# The unsuffixed libraries are also removed here: a tree built before the
# suffix existed still has them, and they would satisfy a link that should
# have gone to the suffixed ones.
pcdir="$prefix_dir/lib/pkgconfig"
for l in avcodec avdevice avfilter avformat avutil postproc swresample swscale; do
	[ -f "$pcdir/lib${l}_mpv.pc" ] && cp "$pcdir/lib${l}_mpv.pc" "$pcdir/lib${l}.pc"
	rm -f "$prefix_dir/lib/lib${l}".so*
done
