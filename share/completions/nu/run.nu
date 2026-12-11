def "nu-complete run completion-modes" [] {
  [bash fish zsh nu all detect]
}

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
  --disable-log
  --trust
  --gen-config(-c)
  --install-completions: string@"nu-complete run completion-modes"
  --install(-i)
  --reinstall(-r)
  --update(-u)
  --uninstall(-x)
  --purge(-p)
  --help(-h)
  target?: string@"nu-complete run targets"
  ...args: string@"nu-complete run targets"
]
