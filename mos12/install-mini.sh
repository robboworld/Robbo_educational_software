#!/bin/bash
# Только принтер Мини: Repetier-Host + Slic3r с профилем ROBBO 3D mini.
exec bash "$(dirname "${BASH_SOURCE[0]}")/install.sh" --only mini "$@"
