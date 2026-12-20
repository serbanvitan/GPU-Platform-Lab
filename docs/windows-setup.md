# Running GPU Platform Lab on Windows

The scripts are bash, so on Windows they run inside WSL2.

1. Install WSL2 with Ubuntu: run `wsl --install -d Ubuntu` in PowerShell as administrator, then restart.
2. Install [Docker Desktop](https://www.docker.com/products/docker-desktop/). In Settings, turn on "Use the WSL 2 based engine" and, under Resources > WSL integration, enable your Ubuntu distribution.
3. In Docker Desktop, give Docker at least 6 GiB of memory (8 GiB or more is better).
4. In the Ubuntu terminal, install the tools:

   ```bash
   sudo apt update && sudo apt install -y make git
   # kind
   curl -Lo ./kind https://kind.sigs.k8s.io/dl/v0.33.0/kind-linux-amd64
   sudo install ./kind /usr/local/bin/kind && rm ./kind
   # kubectl
   curl -LO "https://dl.k8s.io/release/$(curl -Ls https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
   sudo install kubectl /usr/local/bin/kubectl && rm kubectl
   ```

5. Clone the repository inside the Linux file system (for example `~/src`), not under `C:\` or OneDrive. Files under `/mnt/c` are much slower, and OneDrive can rewrite line endings or lock files.

   ```bash
   mkdir -p ~/src && cd ~/src
   git clone https://github.com/serbanvitan/GPU-Platform-Lab.git
   cd GPU-Platform-Lab
   make doctor && make up && make verify
   ```

You can still edit the files from Windows with VS Code: run `code .` in that folder to open it through the WSL extension.
