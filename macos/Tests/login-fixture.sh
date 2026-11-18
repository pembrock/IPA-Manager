#!/bin/sh
printf '\033[32mEnter email: \033[0m'
IFS= read -r email
[ "$email" = fixture@example.invalid ] || exit 11
printf 'Enter password: '
IFS= read -r password
[ "$password" = fixture-password ] || exit 12
printf 'Enter 2FA code: '
IFS= read -r code
[ "$code" = 123456 ] || exit 13
# Even a misbehaving child's echo must not become a stored transcript.
printf '%s %s\n' "$password" "$code"
