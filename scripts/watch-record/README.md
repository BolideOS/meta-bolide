# Film the watch screen

Makes an mp4 of what the watch really shows, at up to 60 frames per second.
For demos and for looking at an animation frame by frame. The small library
it puts into the shell is for development only and never part of an image.

    export ANDROID_SERIAL=<watch>
    ./record.sh install             # restarts the shell
    ./record.sh clip demo demo.sh   # writes demo.mp4
    ./record.sh remove              # restarts the shell again

`demo.sh` is a shell script that runs on the watch. It calls `film` where the
clip begins; the clip ends with the script or at `cut`:

    film
    /tmp/touchgest 160 300 160 60 250   # a swipe: ../watch-regress/touchgest.c
    sleep 2

`record.sh` prints the number of frames and how many were dropped. The picture
is copied from the GPU two frames late so that filming doesn't slow down what
is filmed; the last two frames of a clip are therefore missing. Nothing is
recorded while the picture stands still: the mp4 keeps the real time.

Needs an arm compiler with the EGL and GLES libraries (`CC`, `CFLAGS`), and
python3 with numpy and ffmpeg on the computer. A reboot of the watch removes
everything.
