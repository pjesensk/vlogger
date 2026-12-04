"""Container and isolation tests against the root compose.yaml (T-PROD-122, AC-PROD-011/012).

Static checks always run. The build-and-run test is marked ``container`` and is skipped
when neither podman nor docker is installed.
"""

import re
import shutil
import socket
import subprocess
import time

import pytest
import yaml


@pytest.fixture(scope="module")
def simhub(vehicles_dir):
    return vehicles_dir.parent


@pytest.fixture(scope="module")
def containerfile(simhub):
    return (simhub / "Containerfile").read_text(encoding="utf-8")


@pytest.fixture(scope="module")
def root_compose(simhub):
    return simhub.parent / "compose.yaml"


@pytest.fixture(scope="module")
def compose_file(root_compose):
    return yaml.safe_load(root_compose.read_text(encoding="utf-8"))


@pytest.fixture(scope="module")
def simhub_services(compose_file):
    """Every SimHub service of the single root Compose file, keyed by service name."""
    return {
        name: service
        for name, service in compose_file["services"].items()
        if name.startswith("simhub-")
    }


def test_image_runs_as_a_non_root_user(containerfile):
    users = re.findall(r"^USER\s+(\S+)", containerfile, re.MULTILINE)
    assert users, "Containerfile must set USER"
    assert users[-1].split(":")[0] not in ("root", "0")


def test_image_exposes_exactly_one_port(containerfile):
    assert re.findall(r"^EXPOSE\s+(.+)$", containerfile, re.MULTILINE) == ["35000"]


def _instructions(text):
    """Executable lines only: comments cannot put credentials or endpoints into the image."""
    return "\n".join(line for line in text.splitlines() if not line.lstrip().startswith("#"))


def test_image_contains_no_credentials_or_backend_endpoints(containerfile, simhub_services):
    forbidden = re.compile(r"password|secret|token|api[_-]?key|backend|influx|otlp", re.IGNORECASE)
    assert not forbidden.search(_instructions(containerfile))
    # Everything a SimHub service is given at run time: no secret or backend endpoint.
    for name, service in simhub_services.items():
        runtime = yaml.safe_dump({k: v for k, v in service.items() if k != "container_name"})
        assert not forbidden.search(runtime), name


def test_image_does_not_bake_in_vehicle_data(containerfile):
    copies = re.findall(r"^COPY\s+(.+)$", containerfile, re.MULTILINE)
    assert copies == ["engine/ /opt/vsim/engine/"]


def test_single_compose_file_in_repository(simhub):
    root = simhub.parent
    skip = {"software-factory", "build", "node_modules", ".git", ".venv", ".dart_tool", ".gradle"}
    found = []
    for path in root.rglob("*"):
        if skip.intersection(path.relative_to(root).parts):
            continue
        if path.is_file() and re.fullmatch(r"(docker-)?compose[^/]*\.ya?ml", path.name):
            found.append(path.relative_to(root).as_posix())
    assert found == ["compose.yaml"]


def test_one_simhub_service_per_vehicle_directory(simhub, simhub_services):
    vehicles = sorted(p.name for p in (simhub / "vehicles").iterdir() if p.is_dir())
    assert (
        sorted(name.removeprefix("simhub-").replace("-", "_") for name in simhub_services)
        == vehicles
    )


def test_compose_publishes_one_unique_port_on_localhost_only(simhub_services):
    host_ports = []
    for name, service in simhub_services.items():
        assert len(service["ports"]) == 1, name
        match = re.fullmatch(r"127\.0\.0\.1:(\d+):35000", service["ports"][0])
        assert match, f"{name} must publish 127.0.0.1:<port>:35000"
        host_ports.append(match.group(1))
    assert len(set(host_ports)) == len(host_ports)


def test_compose_is_hardened(simhub_services):
    for name, service in simhub_services.items():
        assert service["user"] == "10001:10001", name
        assert service["read_only"] is True, name
        assert service["cap_drop"] == ["ALL"], name
        assert "no-new-privileges:true" in service["security_opt"], name


def test_compose_mounts_inputs_read_only_and_has_no_environment(simhub_services):
    for name, service in simhub_services.items():
        assert service["volumes"], name
        assert all(volume.endswith(":ro") for volume in service["volumes"]), name
        assert "environment" not in service and "env_file" not in service, name


def test_simhub_and_backend_networks_are_isolated(compose_file, simhub_services):
    services = compose_file["services"]
    simhub_nets = set()
    for name, service in simhub_services.items():
        assert service["networks"] == ["simhub"], name
        simhub_nets.update(service["networks"])
    for name, service in services.items():
        if name not in simhub_services:
            assert not simhub_nets.intersection(service.get("networks", [])), name


def test_simhub_services_share_one_image_built_from_the_simhub_module(simhub_services):
    images = {service["image"] for service in simhub_services.values()}
    assert len(images) == 1
    assert images.pop().split("/")[-1].startswith("vlogger-simhub:")
    assert {service["build"]["context"] for service in simhub_services.values()} == {"./simhub"}


def test_compose_vehicle_files_exist(simhub_services, simhub, profile_dir):
    for name, service in simhub_services.items():
        command = service["command"]
        profile = command[command.index("--profile") + 1].rsplit("/", 1)[1]
        scenario = command[command.index("--scenario") + 1].split("/vehicles/", 1)[1]
        assert (profile_dir / profile).is_file(), name
        assert (simhub / "vehicles" / scenario).is_file(), name


def test_image_carries_version_argument_and_oci_labels(containerfile):
    assert re.search(r"^ARG VERSION", containerfile, re.MULTILINE)
    assert "org.opencontainers.image.version=" in containerfile
    assert "org.opencontainers.image.source=" in containerfile


def test_each_vehicle_directory_holds_only_a_scenario(simhub, profile_dir):
    vehicles = sorted(p.name for p in (simhub / "vehicles").iterdir() if p.is_dir())
    assert vehicles == sorted(p.stem for p in profile_dir.glob("*.yaml"))
    for name in vehicles:
        assert [p.name for p in (simhub / "vehicles" / name).iterdir()] == ["scenario.yaml"]


def test_per_vehicle_simulator_projects_are_gone(simhub):
    assert not (simhub / "lada-simulator").exists()
    assert not (simhub / "bmw-simulator").exists()


def _runtime():
    return shutil.which("podman") or shutil.which("docker")


@pytest.mark.container
@pytest.mark.skipif(_runtime() is None, reason="podman/docker not available")
def test_image_builds_and_serves_elm327(simhub):
    runtime = _runtime()
    tag = "vlogger-simhub:test"
    name = "vsim-container-test"
    subprocess.run(
        [runtime, "build", "-f", str(simhub / "Containerfile"), "-t", tag, str(simhub)],
        check=True,
        timeout=600,
    )
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        port = probe.getsockname()[1]
    subprocess.run(
        [
            runtime,
            "run",
            "-d",
            "--rm",
            "--name",
            name,
            "-p",
            f"127.0.0.1:{port}:35000",
            "-v",
            f"{simhub.parent / 'frontend' / 'assets' / 'vehicle_profiles'}:/profiles:ro",
            "-v",
            f"{simhub / 'vehicles'}:/vehicles:ro",
            tag,
        ],
        check=True,
        timeout=60,
    )
    try:
        deadline = time.monotonic() + 20
        reply = b""
        while time.monotonic() < deadline and b"ELM327" not in reply:
            try:
                with socket.create_connection(("127.0.0.1", port), timeout=2) as client:
                    client.sendall(b"ATI\r")
                    client.settimeout(2)
                    reply = client.recv(256)
            except OSError:
                time.sleep(0.5)
        assert b"ELM327" in reply
        user = subprocess.run(
            [runtime, "exec", name, "id", "-u"], capture_output=True, text=True, check=True
        )
        assert user.stdout.strip() == "10001"
    finally:
        subprocess.run([runtime, "rm", "-f", name], check=False, timeout=60)
