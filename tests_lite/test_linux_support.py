"""Cross-platform and Linux support verification tests."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys

import pytest

ROOT = Path(__file__).resolve().parents[1]


def test_shell_scripts_syntax_and_executable():
    scripts = [
        ROOT / 'setup.sh',
        ROOT / 'start-colayout.sh',
        ROOT / 'tools/project.sh',
        ROOT / 'templates/layout-agent/python.sh',
    ]
    for script in scripts:
        assert script.is_file(), f'Missing script: {script}'
        if os.name != 'nt':
            assert os.access(script, os.X_OK), f'Not executable: {script}'
            proc = subprocess.run(['bash', '-n', str(script)], capture_output=True, text=True)
            assert proc.returncode == 0, f'bash -n failed for {script}: {proc.stderr}'


@pytest.mark.skipif(os.name == 'nt', reason='POSIX launcher verification')
def test_layout_agent_python_sh_launcher(tmp_path):
    kit = tmp_path / 'kit'
    kit.mkdir()
    launcher = kit / 'python.sh'
    launcher.write_bytes((ROOT / 'templates/layout-agent/python.sh').read_bytes())
    launcher.chmod(0o755)
    (kit / 'installation.json').write_text(
        json.dumps({
            'schema_version': 'colayout-customer-runtime-1',
            'connection_mode': 'local-descriptor',
            'python_executable': str(Path(sys.executable).resolve()),
        }),
        encoding='utf-8',
    )
    proc = subprocess.run(
        [str(launcher), '-c', 'import os, sys; print(os.getcwd()); print(sys.version_info[:2])'],
        capture_output=True,
        text=True,
        check=True,
    )
    lines = proc.stdout.strip().splitlines()
    assert Path(lines[0]).resolve() == kit.resolve()
    assert lines[1] == str(sys.version_info[:2])


@pytest.mark.skipif(os.name == 'nt', reason='POSIX fcntl lock verification')
def test_layout_agent_api_exclusive_cli_posix_lock(tmp_path, monkeypatch):
    api_path = ROOT / 'templates/layout-agent/api.py'
    kit_dir = ROOT / 'templates/layout-agent'
    monkeypatch.syspath_prepend(str(kit_dir))
    spec = importlib.util.spec_from_file_location('layout_agent_api_test', api_path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    monkeypatch.setattr(mod, 'STATE', tmp_path / 'runtime/client-state.json')

    with mod.exclusive_cli():
        with pytest.raises(RuntimeError, match='API 调用正在执行'):
            with mod.exclusive_cli():
                pass
    # Lock must be cleanly released after exiting the context manager.
    with mod.exclusive_cli():
        pass


@pytest.mark.skipif(sys.platform != 'linux', reason='Linux zombie detection verification')
def test_drc_worker_alive_detects_reaped_child():
    from colayout_lite.drc import jobs

    proc = subprocess.Popen([sys.executable, '-c', 'pass'])
    jobs._LAUNCHED[proc.pid] = proc
    proc.wait(timeout=5)
    assert not jobs._worker_alive(proc.pid)
    assert proc.pid not in jobs._LAUNCHED


@pytest.mark.skipif(sys.platform == 'win32', reason='Non-Windows PNG icon check')
def test_app_identity_loads_png_icon_on_non_windows():
    from PySide6.QtWidgets import QApplication
    from colayout_lite.app_identity import PNG_ICON_PATH, application_icon

    app = QApplication.instance() or QApplication([])
    assert app is not None
    assert PNG_ICON_PATH.is_file()
    application_icon.cache_clear()
    icon = application_icon()
    assert not icon.isNull()
