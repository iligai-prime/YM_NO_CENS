#!/bin/zsh
cd "$(dirname "$0")"
export PATH="$HOME/flutter/bin:$PATH"

if [ ! -f "build/web/index.html" ]; then
  echo "Building Wave Music release for macOS..."
  flutter create --platforms web .
  flutter build web --release
fi

if ! lsof -iTCP:8787 -sTCP:LISTEN >/dev/null 2>&1; then
  echo "Starting Wave Music local server..."
  nohup dart run tool/local_proxy.dart >/tmp/wave_music_proxy.log 2>&1 &
  sleep 2
fi

if [ -d "/Applications/Google Chrome.app" ]; then
  open -na "Google Chrome" --args --app="http://127.0.0.1:8787" --window-size=430,880
else
  open "http://127.0.0.1:8787"
fi
