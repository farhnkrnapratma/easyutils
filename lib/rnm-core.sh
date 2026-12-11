# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_RNM_CORE_SH_LOADED-} == 1 ]] && return 0
_RNM_CORE_SH_LOADED=1

_rnm_words()
{
  local s=$1 ch i word='' n
  _RNM_WORDS=()
  for ((i = 0; i < ${#s}; i++)); do
    ch=${s:i:1}
    case $ch in
      [A-Za-z0-9])
        if [[ $ch == [A-Z] && $word == *[a-z] ]]; then
          _RNM_WORDS+=("$word")
          word=''
        fi
        word+=$ch
        ;;
      ' ' | '-' | '_' | '.' | '(' | ')' | '[' | ']' | '{' | '}' | '&' | '+' | ',' | ';' | "'" | '"' | '!' | '?' | '#' | '$' | '%' | '@' | '=' | '~' | '^' | '`' | '|' | $'\\' | '/' | '<' | '>' | ':' | '*')
        if [[ -n $word ]]; then
          _RNM_WORDS+=("$word")
          word=''
        fi
        ;;
      *)
        printf -v n '%d' "'$ch"
        if ((n >= 128)); then
          word+=$ch
        elif [[ -n $word ]]; then
          _RNM_WORDS+=("$word")
          word=''
        fi
        ;;
    esac
  done
  if [[ -n $word ]]; then
    _RNM_WORDS+=("$word")
  fi
}

_rnm_cap()
{
  local w=$1 first=${1:0:1} rest=${1:1}
  if [[ $first == [a-z] ]]; then
    first=${first^^}
  fi
  _RNM_CAP=$first$rest
}

_rnm_render()
{
  local style=$1 i w out='' lw
  for ((i = 0; i < ${#_RNM_WORDS[@]}; i++)); do
    w=${_RNM_WORDS[i]}
    case $style in
      kebab | snake)
        lw=${w,,}
        ;;
      screaming_snake)
        lw=${w^^}
        ;;
      camel)
        if ((i == 0)); then
          lw=${w,,}
        else
          _rnm_cap "${w,,}"
          lw=$_RNM_CAP
        fi
        ;;
      pascal)
        _rnm_cap "${w,,}"
        lw=$_RNM_CAP
        ;;
    esac
    if ((i > 0)); then
      case $style in
        kebab) out+=- ;;
        snake | screaming_snake) out+=_ ;;
      esac
    fi
    out+=$lw
  done
  _RNM_RENDERED=$out
}

_rnm_new_name()
{
  local style=$1 name=$2 kind=$3 lead stem='' ext='' rest
  _RNM_NEWNAME=
  _RNM_BASE=
  _RNM_EXT=
  lead=${name%%[!.]*}
  rest=${name#"$lead"}
  if [[ -z $rest ]]; then
    return 1
  fi
  stem=$rest
  if [[ $kind == file ]]; then
    if [[ $rest =~ ^(.+)\.(tar)\.([A-Za-z0-9]{1,8})$ ]]; then
      stem=${BASH_REMATCH[1]}
      ext=.${BASH_REMATCH[2]}.${BASH_REMATCH[3]}
    elif [[ $rest =~ ^(.+)\.([A-Za-z0-9]{1,8})$ ]]; then
      stem=${BASH_REMATCH[1]}
      ext=.${BASH_REMATCH[2]}
    fi
  fi
  _rnm_words "$stem"
  if ((${#_RNM_WORDS[@]} == 0)); then
    return 1
  fi
  _rnm_render "$style"
  if [[ -z $_RNM_RENDERED ]]; then
    return 1
  fi
  _RNM_BASE=$lead$_RNM_RENDERED
  _RNM_EXT=${ext,,}
  _RNM_NEWNAME=$_RNM_BASE$_RNM_EXT
}

_rnm_excluded()
{
  local name=$1 pat
  for pat in "${RNM_INCLUDE[@]}"; do
    # shellcheck disable=SC2053
    if [[ $name == $pat ]]; then
      return 1
    fi
  done
  for pat in "${RNM_EXCLUDE[@]}"; do
    # shellcheck disable=SC2053
    if [[ $name == $pat ]]; then
      return 0
    fi
  done
  return 1
}
