# nushell completion for rnm
export extern "rnm" [
  directory?: path
  --dry-run(-n)
  --rollback: string
  --history
  --force
  --disable-log
  --config: path
  --gen-config(-c)
  --install(-i)
  --reinstall(-r)
  --update(-u)
  --uninstall(-x)
  --purge(-p)
  --version(-V)
  --help(-h)
  --kebab-case
  --snake-case
  --camel-case
  --pascal-case
  --screaming-snake-case
]
