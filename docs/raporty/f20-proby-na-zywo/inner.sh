#!/bin/bash
# Wewnątrz własnej szyny: gnome-keyring na pęku w HOME instancji (tymczasowe hasło pęku), potem aplikacja.
st=$1; shift
printf 'f20-pek' | gnome-keyring-daemon --foreground --unlock --components=secrets > "$st/keyring.log" 2>&1 &
echo $! > "$st/keyring.pid"
sleep 1
exec "$@"
