# GUI Apps
# UniGetUI (https://github.com/marticliment/UniGetUI)
winget install --exact --id MartiCliment.UniGetUI --source winget
# GitHub Desktop (https://desktop.github.com/)
winget install github-desktop
# Cursor (https://cursor.com)
winget install --id "Anysphere.Cursor" --exact --source winget --accept-source-agreements --disable-interactivity --silent --include-unknown --accept-package-agreements --force
# TablePlus (https://tableplus.com/)
winget install --id "TablePlus.TablePlus" --exact --source winget --accept-source-agreements --disable-interactivity --silent --include-unknown --accept-package-agreements --force
winget install -e --id Spotify.Spotify
winget install -e --id Discord.Discord
winget install -e --id Microsoft.VisualStudioCode
# Raycast
winget install -e --id 9PFXXSHC64H3 --source msstore
winget install -e --id Proxyman.Proxyman
winget install -e --id Obsidian.Obsidian
winget install -e --id Docker.DockerDesktop
winget install -e --id T3Tools.T3Code
winget install -e --id Anomaly.OpenCode.Desktop

# CLI Apps
winget install --id=astral-sh.uv  -e
# TODO: find if not possible to use the git shipped with GitHub Desktop?
winget install --id Git.Git -e --source winget
# scrcpy (https://github.com/Genymobile/scrcpy)
winget install -e --id Genymobile.scrcpy
winget install --id GitHub.cli -e
winget install -e --id GLab.GLab
winget install -e --id Rustlang.Rustup
winget install -e --id sharkdp.hyperfine
