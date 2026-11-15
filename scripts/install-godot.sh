#!/bin/bash
set -e
V=4.7.2   # same number as in the cloud environment
cd /tmp
curl -fsSL -o godot.zip "https://github.com/godotengine/godot/releases/download/${V}-stable/Godot_v${V}-stable_linux.x86_64.zip"
unzip -q godot.zip
mkdir -p ~/.local/bin
mv "Godot_v${V}-stable_linux.x86_64" ~/.local/bin/godot
chmod +x ~/.local/bin/godot
