#!/bin/zsh
# Render the whole presentation. Work files and the result stay in .local/presentation-film.
# Pass --assets to also replace the copies in docs/assets that the README uses.
set -e
SRC=${0:a:h}; ROOT=${SRC:h:h:h}; WORK=$ROOT/.local/presentation-film
mkdir -p $WORK/{ui,words,r3d/f,test,seq,out}
cp $SRC/*.{html,css,js,mjs,py} $WORK/; cp $ROOT/Resources/icon-main-transparent.png $WORK/icon.png
cd $WORK
shoot() { node jobs.mjs $1 > $1.json; node shoot.mjs $1.json }
desk() { blender -b --python-exit-code 1 --python desk.py -- eevee "$@" > blender.log }

shoot laptop
shoot textures
# The interface scenes use the 3D wall as a backdrop, and the 3D scene uses the interface as its
# screens. The first pass above only gives Blender something to load while it renders the wall.
desk 0 r3d 32 100 plate
shoot textures
desk 0-161,468-827,1962-2267 r3d/f 32
shoot film
shoot end
blender -b --python-exit-code 1 --python music.py > music.log

for f in {0..2267}; do n=$(printf %04d $f)
 if (( f>=2106 )); then s=ui/e$n
 elif (( f>=1962 || f<162 || (f>=468 && f<828) )); then s=r3d/f/$n
 elif (( f<468 )); then s=ui/f$n
 else s=ui/g$n; fi
 [[ -f $s.png ]] || { echo "Missing frame $s.png" >&2; exit 1 }
 ln -sf ../$s.png seq/$n.png
done

encode() { # output, x264 preset, crf, audio bitrate, extra filters
 ffmpeg -v error -y -framerate 30 -i seq/%04d.png -i music.wav \
  -vf "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p$5" -c:v libx264 -preset $2 -crf $3 \
  -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
  -c:a aac -b:a $4 -af "loudnorm=I=-15:TP=-1.5" -ar 48000 -t 75.6 -movflags +faststart $1
}
encode out/SpaceTabs-Presentation.mp4 slow 16 224k
if [[ $1 == --assets ]]; then
 encode $ROOT/docs/assets/spacetabs-presentation.mp4 veryslow 30 160k ",hqdn3d=1:1:3:3"
 ffmpeg -v error -y -i out/SpaceTabs-Presentation.mp4 -vf "fps=10,scale=800:-1:flags=lanczos" \
  -c:v libwebp_anim -quality 45 -compression_level 4 -loop 0 -an $ROOT/docs/assets/spacetabs-presentation.webp
fi
echo "Wrote $WORK/out/SpaceTabs-Presentation.mp4"
