# nushell completion for mnn
def "nu-complete mnn targets" [] {
  [auto all apt dnf yum zypper pacman apk xbps emerge eopkg snap flatpak rpm_ostree transactional pkg_freebsd pkg_termux pkgin pkg_add port brew nix rustup cargo uv pipx bun pnpm npm conda soar aur winget scoop choco msys2 schedule notify]
}

def "nu-complete mnn colors" [] {
  [auto always never]
}

def "nu-complete mnn levels" [] {
  [user system]
}

def "nu-complete mnn backends" [] {
  [auto systemd cron runit openrc dinit sysvinit launchd schtasks]
}

export extern "mnn" [
  ...target: string@"nu-complete mnn targets"
  --dry-run(-n)
  --verbose(-v)
  --quiet(-q)
  --parallel(-P)
  --jobs(-j): int
  --config: path
  --color: string@"nu-complete mnn colors"
  --disable-log
  --list-targets
  --gen-config(-c)
  --install(-i)
  --reinstall(-r)
  --update(-u)
  --uninstall(-x)
  --purge(-p)
  --version(-V)
  --help(-h)
  --run-job: string
  --scheduler: string
  --backend: string@"nu-complete mnn backends"
  --root: path
  --level: string@"nu-complete mnn levels"
]
