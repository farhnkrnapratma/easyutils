# nushell completion for rnm
export extern "rnm" [
  directory?: path
  --dry-run(-n)
  --rollback: string
  --history
  --force
  --no-log
  --disable-log
  --color: string
  --no-color
  --config: path
  --gen-config(-c)
  --self-update
  --self-uninstall
  --self-purge
  --version(-V)
  --help(-h)
  --kebab-case
  --snake-case
  --camel-case
  --pascal-case
  --screaming-snake-case
]
