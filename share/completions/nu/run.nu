def "nu-complete run targets" [] {
  ^run --targets
  | complete
  | get stdout
  | lines
  | where {|line| $line != "" }
  | each {|line|
      let parts = ($line | split row "\t")
      { value: ($parts | first), description: ($parts | skip 1 | str join "\t") }
    }
}

export extern "run" [
  --dry-run(-n)
  --list(-l)
  --targets
  --file(-f): path
  --set(-s): string
  --init
  --no-log
  --disable-log
  --no-color
  --trust
  --gen-config(-c)
  --self-update
  --self-uninstall
  --self-purge
  --version(-V)
  --help(-h)
  target?: string@"nu-complete run targets"
  ...args: string@"nu-complete run targets"
]
