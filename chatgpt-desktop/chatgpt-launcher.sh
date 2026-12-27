#!/bin/sh

flags_file="${XDG_CONFIG_HOME:-${HOME}/.config}/chatgpt-flags.conf"
carriage_return="$(printf '\r')"

if [ -r "${flags_file}" ]; then
  original_argc=$#

  while IFS= read -r flag || [ -n "${flag}" ]; do
    flag=${flag%"${carriage_return}"}
    leading_space=${flag%%[![:space:]]*}
    flag=${flag#"${leading_space}"}
    trailing_space=${flag##*[![:space:]]}
    flag=${flag%"${trailing_space}"}

    case ${flag} in
      ''|'#'*) continue ;;
    esac

    set -- "$@" "${flag}"
  done < "${flags_file}"

  # Move the original command-line arguments behind the flags read above.
  while [ "${original_argc}" -gt 0 ]; do
    original_arg=$1
    shift
    set -- "$@" "${original_arg}"
    original_argc=$((original_argc - 1))
  done
fi

# Niri's xwayland-satellite cannot pass drags between X11 and Wayland.
prefer_wayland_on_niri() {
  [ "${XDG_SESSION_TYPE:-}" = wayland ] && [ -n "${WAYLAND_DISPLAY:-}" ] || return 1
  case ":${XDG_CURRENT_DESKTOP:-}:" in
    *:niri:*) ;;
    *) return 1 ;;
  esac

  # Respect explicit choices from the flags file and the command line.
  for arg do
    case ${arg} in
      --) break ;;
      --ozone-platform|--ozone-platform=*) return 1 ;;
    esac
  done
  return 0
}

if prefer_wayland_on_niri "$@"; then
  set -- --ozone-platform=wayland "$@"
fi

launcher_dir="$(dirname "$(readlink -f "$0")")"
exec "${launcher_dir}/ChatGPT" "$@"
