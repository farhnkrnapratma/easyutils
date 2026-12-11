#!/usr/bin/env bash
set -Eeuo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
LC_ALL=C
export LC_ALL
# shellcheck source=../../lib/std/core.sh
source -- "$ROOT/lib/std/core.sh"; std::core::import toml

hexenc()
{
  local s=$1 i c out=
  for ((i = 0; i < ${#s}; i++)); do
    printf -v c '%02x' "'${s:i:1}"
    out+=$c
  done
  _HEX=$out
}

emit_record()
{
  local type=$1 value=$2
  shift 2
  local segs='' seg
  for seg; do
    hexenc "$seg"
    segs+=$_HEX,
  done
  hexenc "$value"
  printf '["%s","%s","%s"]' "$type" "${segs%,}" "$_HEX"
}

split_path()
{
  local s=$1
  segs=()
  while [[ $s == *"$TOML_SEP"* ]]; do
    _toml_seg_decode "${s%%"$TOML_SEP"*}"
    segs+=("$_TOML_D")
    s=${s#*"$TOML_SEP"}
  done
  _toml_seg_decode "$s"
  segs+=("$_TOML_D")
}

dump_file()
{
  local file=$1 first=1 p t norm v
  local -a paths segs
  printf '{"file":"%s",' "$(basename -- "$file")"
  if std::toml::load "$file"; then
    printf '"ok":true,"records":['
    mapfile -t paths < <(printf '%s\n' "${!TOML_TYPE[@]}" | LC_ALL=C sort)
    for p in "${paths[@]}"; do
      [[ -n $p ]] || continue
      t=${TOML_TYPE[$p]}
      split_path "${p#"$TOML_SEP"}"
      case $t in
        string | integer | float | boolean | datetime)
          v=${TOML_VAL[$p]}
          norm=$t
          ;;
        inline | implicit | dotted | table | aot-item)
          v=
          norm=table
          ;;
        array | aot)
          v=${TOML_LEN[$p]}
          norm=array
          ;;
        *)
          v=
          norm=$t
          ;;
      esac
      if ((first)); then
        first=0
      else
        printf ','
      fi
      emit_record "$norm" "$v" "${segs[@]}"
    done
    printf ']}\n'
  else
    hexenc "$TOML_ERROR"
    printf '"ok":false,"error_hex":"%s"}\n' "$_HEX"
  fi
}

for f in "$@"; do
  dump_file "$f"
done
