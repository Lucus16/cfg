self: super:

let
  writePythonBin = name: text:
    self.writeTextFile {
      inherit name;
      executable = true;
      destination = "/bin/${name}";
      text = ''
        #!${self.python3}/bin/python
        ${if builtins.isPath text then builtins.readFile text else text}
      '';
    };

in {
  nixos-deploy = self.writeShellScriptBin "nixos-deploy"
    (builtins.readFile ../bin/nixos-deploy);
  next-sink = self.writeShellScriptBin "next-sink"
    (builtins.readFile ../bin/next-sink);
  pwgen = writePythonBin "pwgen" ../bin/pwgen;
  st = import ./st.nix { inherit (super) fetchFromGitHub st; };
  tisdone = self.callPackage ./tisdone.nix { };
  factorio = super.factorio.override (import ./factorio-credentials.nix);
  factorio1 = self.callPackage ./factorio1.nix (import ./factorio-credentials.nix);
  senpai = super.senpai.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      ./senpai-Open-links-on-regular-click.patch
      ./senpai-Exit-on-Ctrl-D.patch
    ];
  });
}
