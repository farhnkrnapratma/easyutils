# nushell completion for hop
def "nu-complete hop shells" [] { [bash zsh fish nushell elvish xonsh pwsh tcsh] }
def "nu-complete hop commands" [] { [keys help check init switch] }
def "nu-complete hop color" [] { [auto always never] }

export extern "hop" [
  command?: string@"nu-complete hop commands"
  argument?: string
  --current: string@"nu-complete hop shells"
  --config: path
  --gen-config(-c)
  --color: string@"nu-complete hop color"
  --no-color
  --no-log
  --disable-log
  --dry-run(-n)
  --self-update
  --self-uninstall
  --self-purge
  --version(-V)
  --help(-h)
]
