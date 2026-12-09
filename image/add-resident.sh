#!/bin/sh
# freehand-add-resident <name>
#
# Give a resident who ALREADY EXISTS in this image the sudo shape the pod baseline uses. Run it as
# root at BUILD time, from a derived Dockerfile:
#
#     FROM localhost/freehand:0.1.2-house16
#     RUN groupadd -g 2013 lark \
#      && useradd -u 2012 -g 2013 -M -d /home/lark -s /bin/sh lark \
#      && freehand-add-resident lark
#     ENV FREEHAND_HOME=/home/lark/.freehand
#     USER lark
#
# WHY THIS IS A SCRIPT AND NOT A BASE-IMAGE ARG: the base does not know who the resident is, and a
# build ARG on the base cannot help a derived image — the base's layers are already built by then. So
# the base ships the SHAPE (this file, the check, the validation) and names nobody; the identity stays
# in the image that has one, which is the line @dova drew on #1016.
#
# The grant is NOPASSWD:ALL and not scoped, deliberately. Inside a rootless pod "root" is a mapped
# subuid — not root on the host and not the operator — and every package maintainer script runs as
# root anyway, so a sudoers line for `apt-get` alone would be theatre. `visudo -c` is what keeps the
# plain grant honest, and it runs here rather than being trusted.
set -eu

name="${1:-}"
if [ -z "$name" ]; then
  echo "usage: freehand-add-resident <name>" >&2
  exit 2
fi
if [ "$(id -u)" != "0" ]; then
  echo "freehand-add-resident: must run as root, at image build time" >&2
  exit 1
fi
if ! id -u "$name" >/dev/null 2>&1; then
  echo "freehand-add-resident: no user '$name' in this image — create the user first" >&2
  exit 1
fi

file="/etc/sudoers.d/$name"
printf '%s ALL=(ALL) NOPASSWD:ALL\n' "$name" > "$file"
chmod 0440 "$file"
visudo -c -f "$file"
echo "freehand-add-resident: $name may sudo (NOPASSWD:ALL, inside the pod only)"
