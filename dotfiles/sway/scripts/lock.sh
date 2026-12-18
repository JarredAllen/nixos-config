dir=${XDG_RUNTIME_DIR:-/tmp}/swaylock
mkdir -p "$dir"

# Screenshot and pixelate each active output separately, so every display gets
# a blurred copy of only its own contents.
args=""
for out in $(swaymsg -t get_outputs | jq -r '.[] | select(.active) | .name'); do
    img="$dir/$out.png"
    grim -o "$out" "$img"
    magick "$img" -scale 10% -scale 1000% "$img"
    args="$args -i $out:$img"
done

swaylock -f $args
