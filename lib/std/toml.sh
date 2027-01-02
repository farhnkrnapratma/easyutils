# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2295
[[ ${_STD_TOML_LOADED-} == 1 ]] && return 0
_STD_TOML_LOADED=1

readonly TOML_SEP=$'\x1f'

declare -gA TOML_TYPE=()
declare -gA TOML_VAL=()
declare -gA TOML_LEN=()
declare -ga TOML_ORDER=()
# shellcheck disable=SC2034
TOML_ERROR=

_TOML_C=
_TOML_L=0
_TOML_P=0
_TOML_LABEL=
_TOML_CUR=
_TOML_S=
_TOML_U=
_TOML_J=
_TOML_R=
_TOML_W=
_TOML_LAST=
_TOML_OUTKEY=
declare -ga _TOML_KEY=()

_toml_fail()
{
  local pre=${_TOML_C:0:_TOML_P}
  local bare=${pre//$'\n'/}
  local rest=${pre##*$'\n'}
  local line=$((${#pre} - ${#bare} + 1))
  TOML_ERROR="$_TOML_LABEL:$line:$((${#rest} + 1)): error: $1"
}

_toml_mark()
{
  if [[ -z ${TOML_TYPE[$1]+x} ]]; then
    TOML_ORDER+=("$1")
  fi
  TOML_TYPE[$1]=$2
}

_toml_join()
{
  local s=$2
  if [[ $s == *[$'\x1e\x1f']* ]]; then
    s=${s//$'\x1e'/$'\x1e0'}
    s=${s//$'\x1f'/$'\x1e1'}
  fi
  _TOML_J=$1$TOML_SEP$s
}

_toml_seg_decode()
{
  _TOML_D=$1
  if [[ $_TOML_D == *$'\x1e'* ]]; then
    _TOML_D=${_TOML_D//$'\x1e1'/$'\x1f'}
    _TOML_D=${_TOML_D//$'\x1e0'/$'\x1e'}
  fi
}

_toml_check_text()
{
  local t=${1//$'\t'/}
  if [[ $t == *[[:cntrl:]]* ]]; then
    _toml_fail "control character not allowed here"
    return 1
  fi
  return 0
}

_toml_check_multiline_text()
{
  local t=${1//$'\t'/}
  t=${t//$'\n'/}
  if [[ $t == *[[:cntrl:]]* ]]; then
    _toml_fail "control character not allowed in string"
    return 1
  fi
  return 0
}

_toml_skip_blank()
{
  local chunk ws
  while :; do
    chunk=${_TOML_C:_TOML_P:256}
    ws=${chunk%%[!$' \t']*}
    _TOML_P=$((_TOML_P + ${#ws}))
    if ((${#ws} < ${#chunk} || ${#chunk} < 256)); then
      return 0
    fi
  done
}

_toml_skip_blank_lines()
{
  local chunk ws
  while :; do
    chunk=${_TOML_C:_TOML_P:256}
    ws=${chunk%%[!$' \t\n']*}
    _TOML_P=$((_TOML_P + ${#ws}))
    if ((${#ws} == 256)); then
      continue
    fi
    if [[ ${_TOML_C:_TOML_P:1} == '#' ]]; then
      _toml_comment || return 1
      continue
    fi
    return 0
  done
}

_toml_skip_ws_nl_raw()
{
  local chunk ws
  while :; do
    chunk=${_TOML_C:_TOML_P:256}
    ws=${chunk%%[!$' \t\n']*}
    _TOML_P=$((_TOML_P + ${#ws}))
    if ((${#ws} != 256)); then
      return 0
    fi
  done
}

_toml_comment()
{
  local chunk body
  chunk=${_TOML_C:_TOML_P:512}
  body=${chunk%%$'\n'*}
  if ((${#body} == ${#chunk} && ${#chunk} == 512)); then
    chunk=${_TOML_C:_TOML_P}
    body=${chunk%%$'\n'*}
  fi
  _toml_check_text "$body" || return 1
  _TOML_P=$((_TOML_P + ${#body}))
}

_toml_line_end()
{
  _toml_skip_blank
  if [[ ${_TOML_C:_TOML_P:1} == '#' ]]; then
    _toml_comment || return 1
  fi
  case ${_TOML_C:_TOML_P:1} in
    '' | $'\n') return 0 ;;
  esac
  _toml_fail "expected end of line"
  return 1
}

_toml_utf8()
{
  local cp=$1 h x fmt=
  local -a b=()
  if ((cp < 0x80)); then
    b=("$cp")
  elif ((cp < 0x800)); then
    b=($((0xC0 | (cp >> 6))) $((0x80 | (cp & 0x3F))))
  elif ((cp < 0x10000)); then
    b=($((0xE0 | (cp >> 12))) $((0x80 | ((cp >> 6) & 0x3F))) $((0x80 | (cp & 0x3F))))
  else
    b=($((0xF0 | (cp >> 18))) $((0x80 | ((cp >> 12) & 0x3F))) $((0x80 | ((cp >> 6) & 0x3F))) $((0x80 | (cp & 0x3F))))
  fi
  for x in "${b[@]}"; do
    printf -v h '%02x' "$x"
    fmt+="\\x$h"
  done
  printf -v _TOML_U '%b' "$fmt"
}

_toml_escape()
{
  local e=${_TOML_C:_TOML_P+1:1} n hex cp re
  case $e in
    b) _TOML_S+=$'\b' ;;
    t) _TOML_S+=$'\t' ;;
    n) _TOML_S+=$'\n' ;;
    f) _TOML_S+=$'\f' ;;
    r) _TOML_S+=$'\r' ;;
    '"') _TOML_S+='"' ;;
    \\) _TOML_S+=$'\\' ;;
    e) _TOML_S+=$'\e' ;;
    x)
      hex=${_TOML_C:_TOML_P+2:2}
      if ! [[ $hex =~ ^[0-9A-Fa-f]{2}$ ]]; then
        _toml_fail "invalid \\x escape"
        return 1
      fi
      cp=$((16#$hex))
      if ((cp == 0)); then
        _toml_fail "NUL is not supported in strings"
        return 1
      fi
      _toml_utf8 "$cp"
      _TOML_S+="$_TOML_U"
      _TOML_P=$((_TOML_P + 4))
      return 0
      ;;
    u | U)
      n=4
      [[ $e == U ]] && n=8
      hex=${_TOML_C:_TOML_P+2:n}
      re="^[0-9A-Fa-f]{$n}\$"
      if ! [[ $hex =~ $re ]]; then
        _toml_fail "invalid unicode escape"
        return 1
      fi
      cp=$((16#$hex))
      if ((cp == 0)); then
        _toml_fail "NUL is not supported in strings"
        return 1
      fi
      if ((cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF))); then
        _toml_fail "unicode escape is not a scalar value"
        return 1
      fi
      _toml_utf8 "$cp"
      _TOML_S+="$_TOML_U"
      _TOML_P=$((_TOML_P + 2 + n))
      return 0
      ;;
    *)
      _toml_fail "invalid escape sequence"
      return 1
      ;;
  esac
  _TOML_P=$((_TOML_P + 2))
}

_toml_str_basic()
{
  local run chunk c
  _TOML_S=
  _TOML_P=$((_TOML_P + 1))
  while :; do
    run=${_TOML_C:_TOML_P:512}
    chunk=${run%%[\"\\$'\n']*}
    _toml_check_text "$chunk" || return 1
    _TOML_S+=$chunk
    _TOML_P=$((_TOML_P + ${#chunk}))
    if ((${#chunk} == 512)); then
      continue
    fi
    c=${_TOML_C:_TOML_P:1}
    case $c in
      '"')
        _TOML_P=$((_TOML_P + 1))
        return 0
        ;;
      \\)
        _toml_escape || return 1
        ;;
      '')
        _toml_fail "unterminated string"
        return 1
        ;;
      *)
        _toml_fail "newline in single-line string"
        return 1
        ;;
    esac
  done
}

_toml_str_basic_ml()
{
  local run chunk c q n r save
  _TOML_S=
  _TOML_P=$((_TOML_P + 3))
  if [[ ${_TOML_C:_TOML_P:1} == $'\n' ]]; then
    _TOML_P=$((_TOML_P + 1))
  fi
  while :; do
    run=${_TOML_C:_TOML_P:512}
    chunk=${run%%[\"\\]*}
    _toml_check_multiline_text "$chunk" || return 1
    _TOML_S+=$chunk
    _TOML_P=$((_TOML_P + ${#chunk}))
    if ((${#chunk} == 512)); then
      continue
    fi
    c=${_TOML_C:_TOML_P:1}
    case $c in
      '')
        _toml_fail "unterminated multi-line string"
        return 1
        ;;
      '"')
        run=${_TOML_C:_TOML_P:8}
        q=${run%%[!\"]*}
        n=${#q}
        if ((n < 3)); then
          _TOML_S+=$q
          _TOML_P=$((_TOML_P + n))
        elif ((n <= 5)); then
          for ((r = 0; r < n - 3; r++)); do
            _TOML_S+='"'
          done
          _TOML_P=$((_TOML_P + n))
          return 0
        else
          _toml_fail "too many quotes at end of multi-line string"
          return 1
        fi
        ;;
      \\)
        save=$_TOML_P
        _TOML_P=$((_TOML_P + 1))
        _toml_skip_blank
        if [[ ${_TOML_C:_TOML_P:1} == $'\n' ]]; then
          _toml_skip_ws_nl_raw
        else
          _TOML_P=$save
          _toml_escape || return 1
        fi
        ;;
    esac
  done
}

_toml_str_literal()
{
  local run chunk c
  _TOML_S=
  _TOML_P=$((_TOML_P + 1))
  while :; do
    run=${_TOML_C:_TOML_P:512}
    chunk=${run%%[\'$'\n']*}
    _toml_check_text "$chunk" || return 1
    _TOML_S+=$chunk
    _TOML_P=$((_TOML_P + ${#chunk}))
    if ((${#chunk} == 512)); then
      continue
    fi
    c=${_TOML_C:_TOML_P:1}
    case $c in
      "'")
        _TOML_P=$((_TOML_P + 1))
        return 0
        ;;
      '')
        _toml_fail "unterminated string"
        return 1
        ;;
      *)
        _toml_fail "newline in single-line string"
        return 1
        ;;
    esac
  done
}

_toml_str_literal_ml()
{
  local run chunk c q n r
  _TOML_S=
  _TOML_P=$((_TOML_P + 3))
  if [[ ${_TOML_C:_TOML_P:1} == $'\n' ]]; then
    _TOML_P=$((_TOML_P + 1))
  fi
  while :; do
    run=${_TOML_C:_TOML_P:512}
    chunk=${run%%\'*}
    _toml_check_multiline_text "$chunk" || return 1
    _TOML_S+=$chunk
    _TOML_P=$((_TOML_P + ${#chunk}))
    if ((${#chunk} == 512)); then
      continue
    fi
    c=${_TOML_C:_TOML_P:1}
    case $c in
      '')
        _toml_fail "unterminated multi-line string"
        return 1
        ;;
      "'")
        run=${_TOML_C:_TOML_P:8}
        q=${run%%[!\']*}
        n=${#q}
        if ((n < 3)); then
          _TOML_S+=$q
          _TOML_P=$((_TOML_P + n))
        elif ((n <= 5)); then
          for ((r = 0; r < n - 3; r++)); do
            _TOML_S+="'"
          done
          _TOML_P=$((_TOML_P + n))
          return 0
        else
          _toml_fail "too many quotes at end of multi-line string"
          return 1
        fi
        ;;
    esac
  done
}

_toml_key()
{
  local rest seg c
  _TOML_KEY=()
  while :; do
    _toml_skip_blank
    c=${_TOML_C:_TOML_P:1}
    case $c in
      '"')
        if ! _toml_str_basic; then
          return 1
        fi
        seg=$_TOML_S
        ;;
      "'")
        if ! _toml_str_literal; then
          return 1
        fi
        seg=$_TOML_S
        ;;
      *)
        rest=${_TOML_C:_TOML_P:128}
        seg=${rest%%[!A-Za-z0-9_-]*}
        if ((${#seg} == 128)); then
          rest=${_TOML_C:_TOML_P}
          seg=${rest%%[!A-Za-z0-9_-]*}
        fi
        if [[ -z $seg ]]; then
          _toml_fail "expected a key"
          return 1
        fi
        _TOML_P=$((_TOML_P + ${#seg}))
        ;;
    esac
    _TOML_KEY+=("$seg")
    _toml_skip_blank
    if [[ ${_TOML_C:_TOML_P:1} == '.' ]]; then
      _TOML_P=$((_TOML_P + 1))
      continue
    fi
    return 0
  done
}

_toml_dotted_parent()
{
  local -n _tdk=$2
  local cur=$1 p i n=${#_tdk[@]}
  for ((i = 0; i < n - 1; i++)); do
    _toml_join "$cur" "${_tdk[i]}"
    p=$_TOML_J
    if [[ -z ${TOML_TYPE[$p]+x} ]]; then
      _toml_mark "$p" dotted
    elif [[ ${TOML_TYPE[$p]} != dotted ]]; then
      _toml_fail "key redefines an existing table or value"
      return 1
    fi
    cur=$p
  done
  _TOML_W=$cur
}

_toml_scalar()
{
  local path=$1 rest tok delim=$']\t\n ,}#' type='' val='' rc=0 tt
  rest=${_TOML_C:_TOML_P:256}
  tok=${rest%%[$delim]*}
  if ((${#tok} == 256)); then
    rest=${_TOML_C:_TOML_P}
    tok=${rest%%[$delim]*}
  fi
  if [[ ${#tok} == 10 && ${tok:4:1} == - && ${rest:10:1} == ' ' ]]; then
    tt=${rest:11}
    tt=${tt%%[$delim]*}
    if [[ $tt == ??:* ]]; then
      tok="$tok $tt"
    fi
  fi
  if [[ -z $tok ]]; then
    _toml_fail "expected a value"
    return 1
  fi
  case $tok in
    true | false)
      type=boolean
      val=$tok
      ;;
    inf | +inf | -inf | nan | +nan | -nan)
      type=float
      val=$tok
      ;;
    *)
      if [[ ${tok:4:1} == - || ${tok:2:1} == : || $tok == *' '* ]] && _toml_is_datetime "$tok"; then
        type=datetime
        val=$tok
      else
        _toml_number "$tok" || rc=$?
        case $rc in
          0)
            type=$_TOML_T
            val=$_TOML_U
            ;;
          2) return 1 ;;
          *)
            _toml_fail "invalid value"
            return 1
            ;;
        esac
      fi
      ;;
  esac
  _toml_mark "$path" "$type"
  TOML_VAL[$path]=$val
  _TOML_P=$((_TOML_P + ${#tok}))
}

_toml_number()
{
  local tok=$1 sign='' body=$1 neg=0 rc=0
  case $tok in
    [+-]*)
      sign=${tok:0:1}
      body=${tok:1}
      ;;
  esac
  if [[ -n $body && $body != *[!0-9]* ]]; then
    if [[ ${#body} -gt 1 && ${body:0:1} == 0 ]]; then
      return 1
    fi
    [[ $sign == - ]] && neg=1
    _toml_int_decimal "$body" "$neg" || return 2
    if ((neg)) && [[ $body != 0 ]]; then
      _TOML_U=-$body
    else
      _TOML_U=$body
    fi
    _TOML_T=integer
    return 0
  fi
  case $tok in
    0[xob]*)
      _toml_is_integer "$tok" || rc=$?
      case $rc in
        0)
          _TOML_T=integer
          return 0
          ;;
        2) return 2 ;;
      esac
      return 1
      ;;
  esac
  if [[ $tok == *[.eE]* && $tok != *_* ]]; then
    if _toml_is_float "$tok"; then
      _TOML_T=float
      _TOML_U=$tok
      return 0
    fi
    return 1
  fi
  _toml_is_integer "$tok" || rc=$?
  case $rc in
    0)
      _TOML_T=integer
      return 0
      ;;
    2) return 2 ;;
  esac
  if _toml_is_float "$tok"; then
    _TOML_T=float
    _TOML_U=${tok//_/}
    return 0
  fi
  return 1
}

_toml_is_datetime()
{
  local tok=$1 y mo d h mi sec
  local re_date='^([0-9]{4})-([0-9]{2})-([0-9]{2})([Tt ]([0-9]{2}):([0-9]{2})(:([0-9]{2})(\.[0-9]+)?)?([Zz]|[+-]([0-9]{2}):([0-9]{2}))?)?$'
  local re_time='^([0-9]{2}):([0-9]{2})(:([0-9]{2})(\.[0-9]+)?)?$'
  if [[ $tok =~ $re_date ]]; then
    y=$((10#${BASH_REMATCH[1]}))
    mo=$((10#${BASH_REMATCH[2]}))
    d=$((10#${BASH_REMATCH[3]}))
    if ((mo < 1 || mo > 12)); then
      return 1
    fi
    local dim=31
    case $mo in
      4 | 6 | 9 | 11) dim=30 ;;
      2)
        dim=28
        if ((y % 4 == 0 && (y % 100 != 0 || y % 400 == 0))); then
          dim=29
        fi
        ;;
    esac
    if ((d < 1 || d > dim)); then
      return 1
    fi
    if [[ -n ${BASH_REMATCH[5]-} ]]; then
      h=$((10#${BASH_REMATCH[5]}))
      mi=$((10#${BASH_REMATCH[6]}))
      sec=0
      [[ -n ${BASH_REMATCH[8]-} ]] && sec=$((10#${BASH_REMATCH[8]}))
      if ((h > 23 || mi > 59 || sec > 59)); then
        return 1
      fi
    fi
    if [[ -n ${BASH_REMATCH[11]-} ]]; then
      if ((10#${BASH_REMATCH[11]} > 23 || 10#${BASH_REMATCH[12]} > 59)); then
        return 1
      fi
    fi
    return 0
  fi
  if [[ $tok =~ $re_time ]]; then
    h=$((10#${BASH_REMATCH[1]}))
    mi=$((10#${BASH_REMATCH[2]}))
    sec=0
    [[ -n ${BASH_REMATCH[4]-} ]] && sec=$((10#${BASH_REMATCH[4]}))
    ((h <= 23 && mi <= 59 && sec <= 59))
    return
  fi
  return 1
}

_toml_is_integer()
{
  local tok=$1 sign='' digits radix neg=0
  if [[ $tok =~ ^[+-]?(0|[1-9](_?[0-9])*)$ ]]; then
    digits=${tok#[+-]}
    digits=${digits//_/}
    if [[ $tok == -* && $digits != 0 ]]; then
      sign=-
      neg=1
    fi
    _toml_int_decimal "$digits" "$neg" || return 2
    _TOML_U=$sign$digits
    return 0
  fi
  if [[ $tok =~ ^0x[0-9A-Fa-f](_?[0-9A-Fa-f])*$ ]]; then
    radix=16
    digits=${tok#0x}
  elif [[ $tok =~ ^0o[0-7](_?[0-7])*$ ]]; then
    radix=8
    digits=${tok#0o}
  elif [[ $tok =~ ^0b[01](_?[01])*$ ]]; then
    radix=2
    digits=${tok#0b}
  else
    return 1
  fi
  digits=${digits//_/}
  _toml_int_radix "$radix" "$digits" || return 2
  return 0
}

_toml_int_decimal()
{
  local digits=$1 neg=$2 limit=9223372036854775807
  if ((${#digits} < 19)); then
    return 0
  fi
  if ((neg)); then
    limit=9223372036854775808
  fi
  # shellcheck disable=SC2071
  if ((${#digits} == 19)) && [[ $digits < $limit || $digits == "$limit" ]]; then
    return 0
  fi
  _toml_fail "integer is outside the signed 64-bit range"
  return 1
}

_toml_int_radix()
{
  local radix=$1 digits=$2 i d value=0 max=9223372036854775807
  for ((i = 0; i < ${#digits}; i++)); do
    d=$((16#${digits:i:1}))
    if ((value > (max - d) / radix)); then
      _toml_fail "integer is outside the signed 64-bit range"
      return 1
    fi
    value=$((value * radix + d))
  done
  _TOML_U=$value
  return 0
}

_toml_is_float()
{
  local tok=$1
  [[ $tok =~ ^[+-]?(0|[1-9](_?[0-9])*)((\.[0-9](_?[0-9])*)([eE][+-]?[0-9](_?[0-9])*)?|[eE][+-]?[0-9](_?[0-9])*)$ ]]
}

_toml_array()
{
  local store=$1 n=0 elem
  _TOML_P=$((_TOML_P + 1))
  _toml_mark "$store" array
  while :; do
    _toml_skip_blank_lines || return 1
    if [[ ${_TOML_C:_TOML_P:1} == ']' ]]; then
      _TOML_P=$((_TOML_P + 1))
      TOML_LEN[$store]=$n
      return 0
    fi
    _toml_join "$store" "$n"
    elem=$_TOML_J
    _toml_value "$elem" || return 1
    n=$((n + 1))
    _toml_skip_blank_lines || return 1
    case ${_TOML_C:_TOML_P:1} in
      ',') _TOML_P=$((_TOML_P + 1)) ;;
      ']')
        _TOML_P=$((_TOML_P + 1))
        TOML_LEN[$store]=$n
        return 0
        ;;
      *)
        _toml_fail "expected ',' or ']' in array"
        return 1
        ;;
    esac
  done
}

_toml_inline()
{
  local store=$1 cur kp
  local -a ikeys
  _TOML_P=$((_TOML_P + 1))
  _toml_mark "$store" inline
  _toml_skip_blank_lines || return 1
  if [[ ${_TOML_C:_TOML_P:1} == '}' ]]; then
    _TOML_P=$((_TOML_P + 1))
    return 0
  fi
  while :; do
    _toml_key || return 1
    ikeys=("${_TOML_KEY[@]}")
    _toml_skip_blank
    if [[ ${_TOML_C:_TOML_P:1} != '=' ]]; then
      _toml_fail "expected '=' after key"
      return 1
    fi
    _TOML_P=$((_TOML_P + 1))
    _toml_skip_blank
    _toml_dotted_parent "$store" ikeys || return 1
    cur=$_TOML_W
    _toml_join "$cur" "${ikeys[${#ikeys[@]} - 1]}"
    kp=$_TOML_J
    _toml_value "$kp" || return 1
    _toml_skip_blank_lines || return 1
    case ${_TOML_C:_TOML_P:1} in
      ',')
        _TOML_P=$((_TOML_P + 1))
        _toml_skip_blank_lines || return 1
        if [[ ${_TOML_C:_TOML_P:1} == '}' ]]; then
          _TOML_P=$((_TOML_P + 1))
          return 0
        fi
        ;;
      '}')
        _TOML_P=$((_TOML_P + 1))
        return 0
        ;;
      *)
        _toml_fail "expected ',' or '}' in inline table"
        return 1
        ;;
    esac
  done
}

_toml_value()
{
  local path=$1
  if [[ -n ${TOML_TYPE[$path]+x} ]]; then
    _toml_fail "duplicate key"
    return 1
  fi
  case ${_TOML_C:_TOML_P:1} in
    '"')
      if [[ ${_TOML_C:_TOML_P:3} == '"""' ]]; then
        _toml_str_basic_ml || return 1
      else
        _toml_str_basic || return 1
      fi
      _toml_mark "$path" string
      TOML_VAL[$path]=$_TOML_S
      ;;
    "'")
      if [[ ${_TOML_C:_TOML_P:3} == "'''" ]]; then
        _toml_str_literal_ml || return 1
      else
        _toml_str_literal || return 1
      fi
      _toml_mark "$path" string
      TOML_VAL[$path]=$_TOML_S
      ;;
    '[') _toml_array "$path" || return 1 ;;
    '{') _toml_inline "$path" || return 1 ;;
    *) _toml_scalar "$path" || return 1 ;;
  esac
}

_toml_header_parent()
{
  local cur='' p i n=${#_TOML_KEY[@]}
  for ((i = 0; i < n - 1; i++)); do
    _toml_join "$cur" "${_TOML_KEY[i]}"
    p=$_TOML_J
    if [[ -z ${TOML_TYPE[$p]+x} ]]; then
      _toml_mark "$p" implicit
      cur=$p
      continue
    fi
    case ${TOML_TYPE[$p]} in
      implicit | table | dotted) cur=$p ;;
      aot)
        local aot_len=${TOML_LEN[$p]}
        _toml_join "$p" "$((aot_len - 1))"
        cur=$_TOML_J
        ;;
      *)
        _toml_fail "table name conflicts with an existing key or value"
        return 1
        ;;
    esac
  done
  _TOML_W=$cur
  _TOML_LAST=${_TOML_KEY[n - 1]}
}

_toml_header()
{
  local aot=0 p
  _TOML_P=$((_TOML_P + 1))
  if [[ ${_TOML_C:_TOML_P:1} == '[' ]]; then
    aot=1
    _TOML_P=$((_TOML_P + 1))
  fi
  _toml_key || return 1
  _toml_skip_blank
  if [[ ${_TOML_C:_TOML_P:1} != ']' ]]; then
    _toml_fail "expected ']' to close table header"
    return 1
  fi
  _TOML_P=$((_TOML_P + 1))
  if ((aot)); then
    if [[ ${_TOML_C:_TOML_P:1} != ']' ]]; then
      _toml_fail "expected ']]' to close array of tables header"
      return 1
    fi
    _TOML_P=$((_TOML_P + 1))
  fi
  _toml_header_parent || return 1
  _toml_join "$_TOML_W" "$_TOML_LAST"
  p=$_TOML_J
  if ((aot)); then
    _toml_header_aot "$p" || return 1
  else
    _toml_header_table "$p" || return 1
  fi
  _toml_line_end
}

_toml_header_table()
{
  local p=$1
  case ${TOML_TYPE[$p]-} in
    '') _toml_mark "$p" table ;;
    implicit) _toml_mark "$p" table ;;
    *)
      _toml_fail "table defined more than once"
      return 1
      ;;
  esac
  _TOML_CUR=$p
}

_toml_header_aot()
{
  local p=$1 n elem
  case ${TOML_TYPE[$p]-} in
    '')
      _toml_mark "$p" aot
      TOML_LEN[$p]=0
      ;;
    aot) ;;
    *)
      _toml_fail "array of tables conflicts with an existing table or value"
      return 1
      ;;
  esac
  n=${TOML_LEN[$p]}
  _toml_join "$p" "$n"
  elem=$_TOML_J
  _toml_mark "$elem" 'aot-item'
  TOML_LEN[$p]=$((n + 1))
  _TOML_CUR=$elem
}

_toml_keyval()
{
  local -a keys
  _toml_key || return 1
  keys=("${_TOML_KEY[@]}")
  _toml_skip_blank
  if [[ ${_TOML_C:_TOML_P:1} != '=' ]]; then
    _toml_fail "expected '=' after key"
    return 1
  fi
  _TOML_P=$((_TOML_P + 1))
  _toml_skip_blank
  _toml_dotted_parent "$_TOML_CUR" keys || return 1
  _toml_join "$_TOML_W" "${keys[${#keys[@]} - 1]}"
  _toml_value "$_TOML_J" || return 1
  _toml_line_end
}

_toml_document()
{
  local c
  _TOML_CUR=
  while :; do
    _toml_skip_blank
    c=${_TOML_C:_TOML_P:1}
    case $c in
      '') return 0 ;;
      $'\n') _TOML_P=$((_TOML_P + 1)) ;;
      '#') _toml_comment || return 1 ;;
      '[') _toml_header || return 1 ;;
      *) _toml_keyval || return 1 ;;
    esac
  done
}

_toml_reset()
{
  TOML_TYPE=()
  TOML_ORDER=()
  TOML_VAL=()
  TOML_LEN=()
  TOML_ERROR=
  _TOML_CUR=
  _TOML_P=0
}

std::toml::load_string()
{
  local LC_ALL=C
  _TOML_LABEL=$1
  _TOML_C=$2
  _TOML_C=${_TOML_C//$'\r\n'/$'\n'}
  _TOML_L=${#_TOML_C}
  _toml_reset
  if ! _toml_document; then
    return 1
  fi
}

std::toml::load()
{
  local file=$1 size bytes text
  if [[ ! -f $file || ! -r $file ]]; then
    TOML_ERROR="$file: cannot read file"
    return 1
  fi
  local LC_ALL=C
  IFS= read -r -d '' text < "$file" || true
  bytes=$(wc -c < "$file")
  size=${bytes//[!0-9]/}
  if ((${#text} != size)); then
    # shellcheck disable=SC2034
    TOML_ERROR="$file: NUL bytes are not supported"
    return 1
  fi
  std::toml::load_string "$file" "$text"
}

_toml_path()
{
  _TOML_R=
  local s
  for s; do
    _toml_join "$_TOML_R" "$s"
    _TOML_R=$_TOML_J
  done
}

std::toml::type()
{
  local -n _tto=$1
  shift
  _toml_path "$@"
  _tto=${TOML_TYPE[$_TOML_R]-}
  [[ -n $_tto ]]
}

std::toml::get()
{
  local -n _tgo=$1
  shift
  _toml_path "$@"
  local t=${TOML_TYPE[$_TOML_R]-}
  case $t in
    string | integer | float | boolean | datetime)
      _tgo=${TOML_VAL[$_TOML_R]}
      return 0
      ;;
  esac
  return 1
}

std::toml::len()
{
  local -n _tlo=$1
  shift
  _toml_path "$@"
  case ${TOML_TYPE[$_TOML_R]-} in
    array | aot)
      _tlo=${TOML_LEN[$_TOML_R]}
      return 0
      ;;
  esac
  return 1
}

std::toml::has()
{
  _toml_path "$@"
  [[ -n ${TOML_TYPE[$_TOML_R]+x} ]]
}

std::toml::keys()
{
  local -n _tko=$1
  shift
  _toml_path "$@"
  local prefix=$_TOML_R$TOML_SEP p rest
  _tko=()
  for p in "${TOML_ORDER[@]}"; do
    [[ $p == "$prefix"* ]] || continue
    rest=${p#"$prefix"}
    [[ $rest != *"$TOML_SEP"* ]] || continue
    _toml_seg_decode "$rest"
    _tko+=("$_TOML_D")
  done
}
