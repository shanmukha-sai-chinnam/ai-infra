{
  description = "AI Infrastructure Mastery Roadmap Local-First Development Environment";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = {
    self,
    nixpkgs,
    flake-utils,
  }:
    flake-utils.lib.eachDefaultSystem (system: let
      pkgs = import nixpkgs {
        inherit system;
        config = {
          allowUnfree = true;
        };
      };
    in {
      devShells.default = pkgs.mkShell {
        name = "ai-infra-dev";

        packages = with pkgs; [
          # Local Kubernetes & Cluster Tooling
          kind
          kubectl
          kubernetes-helm
          k9s
          kubeconform
          yq-go
          jq

          # Infrastructure as Code & Security Scanning
          opentofu
          tflint
          trivy

          # Load Testing & Benchmarking
          k6
          python3Packages.locust

          # Task Automation & Build
          just
          alejandra

          # Languages & Toolchains
          go
          python3
          uv
        ];

        shellHook = ''
          export AI_INFRA_ROOT="$(pwd)"
          export KUBECONFIG="''${AI_INFRA_ROOT}/.kube/config"
          mkdir -p "''${AI_INFRA_ROOT}/.kube"
          echo "[ai-infra] Nix devShell active. Local Kubernetes, OpenTofu, and benchmarking toolchain loaded."
        '';
      };
    });
}
