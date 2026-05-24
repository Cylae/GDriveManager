import pytest
import os
import tempfile
import platform
from unittest.mock import patch, MagicMock
from core_logic import GDriveOptimizerCore

@pytest.fixture
def core():
    return GDriveOptimizerCore(logger=MagicMock())

def test_detect_os_and_paths_windows(core, monkeypatch):
    core.os_type = "Windows"
    monkeypatch.setenv("LOCALAPPDATA", "C:\\Users\\Test\\AppData\\Local")

    result = core.detect_os_and_paths()

    assert result is True
    assert core.base_dir == "C:\\Users\\Test\\AppData\\Local\\Google\\DriveFS"
    assert core.lost_found_dir == "C:\\Users\\Test\\AppData\\Local\\Google\\DriveFS\\lost_and_found"

@patch('subprocess.run')
def test_kill_drive_process_windows(mock_run, core):
    core.os_type = "Windows"
    core.kill_drive_process()
    mock_run.assert_called_once()
    assert "Stop-Process" in mock_run.call_args[0][0][2]

@patch('subprocess.run')
def test_kill_drive_process_unix(mock_run, core):
    core.os_type = "Darwin"
    core.kill_drive_process()
    assert mock_run.call_count == 2
    assert "pkill" in mock_run.call_args_list[0][0][0]

def test_backup_lost_found_with_files(core, tmp_path):
    lost_found = tmp_path / "lost_and_found"
    lost_found.mkdir()
    (lost_found / "test.txt").write_text("dummy data")

    local_stash = tmp_path / "GD_LostFound_Stash"

    core.lost_found_dir = str(lost_found)
    core.local_temp_stash = str(local_stash)

    core.backup_lost_found()

    assert core.has_files_to_move is True
    assert (local_stash / "test.txt").exists()
    assert not (lost_found / "test.txt").exists()

def test_clear_content_cache(core, tmp_path):
    base_dir = tmp_path / "DriveFS"
    content_cache = base_dir / "content_cache"
    content_cache.mkdir(parents=True)

    (content_cache / "cache_file1.tmp").write_text("data")
    (content_cache / "cache_dir").mkdir()

    core.base_dir = str(base_dir)
    core.clear_content_cache()

    # ensure it's emptied but directory remains (or is handled correctly)
    assert content_cache.exists()
    assert len(list(content_cache.iterdir())) == 0

@patch('shutil.move')
@patch('os.path.exists')
def test_migrate_to_cloud_success(mock_exists, mock_move, core):
    core.has_files_to_move = True
    core.os_type = "Windows"

    # Mocking that D:\My Drive exists
    def side_effect(path):
        if "D:\\My Drive" in path:
            return True
        return False
    mock_exists.side_effect = side_effect

    with patch('os.listdir', return_value=['file1.txt']):
        with patch('shutil.rmtree'):
            core.migrate_to_cloud()

    mock_move.assert_called_once()
