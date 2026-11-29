#!/usr/bin/env python3
"""Copy the config files from --input to --output, only keeping some necessary configuration files"""

import argparse
import os
import shutil
from pathlib import Path


def copy_config_file(source_file: Path, destination_file: Path) -> None:
    if source_file.is_file():
        destination_file.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source_file, destination_file)


def list_directories(directory_path: Path, *, follow_symlinks: bool = False):
    if directory_path.is_dir() and not directory_path.is_symlink():
        with os.scandir(directory_path) as entries:
            yield from (
                Path(entry.path)
                for entry in entries
                if entry.is_dir(follow_symlinks=follow_symlinks)
            )


def copy_configs(
    source_servers: Path,
    output_servers: Path,
    source_compose: Path,
    output_compose: Path,
) -> None:
    output_servers.mkdir(parents=True, exist_ok=True)
    output_compose.mkdir(parents=True, exist_ok=True)

    for server in list_directories(source_servers):
        output_server = output_servers / server.name
        output_server.mkdir(parents=True, exist_ok=True)
        copy_config_file(
            server / "config/config.yml", output_server / "config/config.yml"
        )
        for app in list_directories(server / "docker-apps"):
            output_app = output_server / "docker-apps" / app.name
            output_app.mkdir(parents=True, exist_ok=True)
            copy_config_file(
                app / "config/config.yml", output_app / "config/config.yml"
            )

    for app_type in list_directories(source_compose, follow_symlinks=True):
        output_app_type = output_compose / app_type.name
        output_app_type.mkdir(parents=True, exist_ok=True)
        copy_config_file(app_type / "config.yml", output_app_type / "config.yml")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--input",
        type=Path,
        required=True,
        help="Root for the original input filesystem tree containing sites and docker-compose",
    )
    parser.add_argument(
        "--output",
        type=Path,
        required=True,
        help="Root for the filtered output filesystem tree",
    )
    args = parser.parse_args()

    copy_configs(
        args.input / "sites/home/servers",
        args.output / "sites/home/servers",
        args.input / "docker-compose",
        args.output / "docker-compose",
    )
