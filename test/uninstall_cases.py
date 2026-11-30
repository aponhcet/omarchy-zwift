#!/usr/bin/env python3
"""Run uninstall.sh against a fake home. Does not touch the real Zwift install."""

import os
import pty
import shutil
import subprocess
import tempfile
import threading
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FAKE = ROOT / "test" / "fakepath"
REAL_HOME = Path(os.environ["HOME"])


def fail(message):
    raise SystemExit("qa: " + message)


def snapshot(path):
    if not path.exists():
        return None
    st = path.stat()
    return (st.st_mtime_ns, st.st_size)


def run_pty(argv, env):
    master, slave = pty.openpty()
    proc = subprocess.Popen(
        argv,
        stdin=slave,
        stdout=slave,
        stderr=slave,
        env=env,
        close_fds=True,
    )
    os.close(slave)
    chunks = []

    def read_output():
        while True:
            try:
                data = os.read(master, 4096)
            except OSError:
                break
            if not data:
                break
            chunks.append(data)

    reader = threading.Thread(target=read_output)
    reader.start()
    rc = proc.wait()
    reader.join()
    os.close(master)
    return rc, b"".join(chunks).decode(errors="replace")


def prepare(work, fixture):
    home = work / "home"
    (home / ".local/bin").mkdir(parents=True)
    (home / ".local/share/zwift").mkdir(parents=True)
    (home / ".local/share/zwift-wine").mkdir(parents=True)
    (home / ".local/share/applications").mkdir(parents=True)
    (home / ".config/hypr/apps").mkdir(parents=True)
    (home / ".cache/omarchy-zwift").mkdir(parents=True)
    (home / ".cache/zwift").mkdir(parents=True)
    (home / "Documents/Zwift").mkdir(parents=True)
    (home / ".local/share/zwift/ZwiftApp.exe").write_text("game\n")
    (home / ".local/share/zwift-wine/system.reg").write_text("prefix\n")
    (home / "Documents/Zwift/ride.fit").write_text("ride\n")
    (home / ".cache/omarchy-zwift/dxvk.tar.gz").write_text("cache\n")
    (home / ".cache/zwift/download").write_text("cache\n")
    (home / ".local/share/applications/zwift.desktop").write_text("desktop\n")
    (home / ".config/hypr/apps/zwift.lua").write_text("rule\n")
    for name in (
        "zwift-start",
        "zwift-show",
        "zwift-bootstrap",
        "zwift-bootstrap-ble",
        "omarchy-install-gaming-zwift",
    ):
        (home / ".local/bin" / name).write_text("bin\n")
    hypr = home / ".config/hypr/hyprland.lua"
    shutil.copyfile(ROOT / "test/fixtures" / fixture, hypr)
    link = work / "omarchy-link"
    link.symlink_to("/tmp")
    return home, link


def invoke(work, home, link, script, answers, running=False, package=False):
    answer_file = work / "answers"
    answer_file.write_text(answers)
    log = work / "log"
    log.write_text("")
    env = os.environ.copy()
    env["HOME"] = str(home)
    env["PATH"] = str(FAKE) + ":/usr/bin:/bin"
    # The installer honors XDG data and cache dirs. Leave them unset so a
    # test cannot delete the real Zwift files when those vars point at $HOME.
    for name in (
        "XDG_DATA_HOME",
        "XDG_CACHE_HOME",
        "XDG_CONFIG_HOME",
        "XDG_STATE_HOME",
    ):
        env.pop(name, None)
    env["ZWIFT_TEST_ANSWERS"] = str(answer_file)
    env["ZWIFT_TEST_LOG"] = str(log)
    env["OMARCHY_ZWIFT_LINK"] = str(link)
    env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
    if running:
        marker = work / "running"
        marker.write_text("1\n")
        env["ZWIFT_TEST_RUNNING"] = str(marker)
    else:
        env.pop("ZWIFT_TEST_RUNNING", None)
    if package:
        marker = work / "package"
        marker.write_text("1\n")
        env["ZWIFT_TEST_PKG"] = str(marker)
    else:
        env.pop("ZWIFT_TEST_PKG", None)
    rc, output = run_pty(script, env)
    return rc, output, log.read_text()


def assert_removed(home):
    for relative in (
        ".local/share/zwift",
        ".local/share/zwift-wine",
        ".local/share/applications/zwift.desktop",
        ".local/bin/zwift-start",
        ".local/bin/zwift-show",
        ".local/bin/zwift-bootstrap",
        ".local/bin/zwift-bootstrap-ble",
        ".local/bin/omarchy-install-gaming-zwift",
        ".config/hypr/apps/zwift.lua",
        ".cache/omarchy-zwift",
        ".cache/zwift",
    ):
        if (home / relative).exists():
            fail(f"{relative} was not removed")


def case_keeps_rides():
    work = Path(tempfile.mkdtemp(prefix="omarchy-zwift-qa-"))
    try:
        home, link = prepare(work, "hyprland-inline.lua")
        rc, output, log = invoke(
            work, home, link, [str(ROOT / "uninstall.sh")], "yes\nno\n"
        )
        if rc != 0:
            fail("keeping rides exited " + str(rc) + "\n" + output)
        assert_removed(home)
        if not (home / "Documents/Zwift/ride.fit").is_file():
            fail("rides were deleted")
        hypr = (home / ".config/hypr/hyprland.lua").read_text()
        if "zwiftapp" in hypr or "Zwift" in hypr:
            fail("inline Zwift rule remains:\n" + hypr)
        if "LIBVA_DRIVER_NAME" not in hypr or "totalwarhammer3" not in hypr:
            fail("other Hyprland config was removed:\n" + hypr)
        prefix = str(home / ".local/share/zwift-wine")
        if f"wineserver {prefix}" not in log:
            fail("wineserver was not stopped for the prefix:\n" + log)
        if f"sudo rm -f {link}" not in log:
            fail("omarchy command symlink was not removed:\n" + log)
        if "hyprctl" in log or "wine-staging" in log or "drop " in log:
            fail("uninstall touched the desktop session or Wine:\n" + log)
        if not link.is_symlink():
            fail("fake sudo deleted the symlink itself")
    finally:
        shutil.rmtree(work)


def case_deletes_rides():
    work = Path(tempfile.mkdtemp(prefix="omarchy-zwift-qa-"))
    try:
        home, link = prepare(work, "hyprland-marked.lua")
        rc, output, _log = invoke(
            work, home, link, [str(ROOT / "uninstall.sh")], "yes\nyes\n"
        )
        if rc != 0:
            fail("deleting rides exited " + str(rc) + "\n" + output)
        if (home / "Documents/Zwift").exists():
            fail("rides were kept after the second yes")
        hypr = (home / ".config/hypr/hyprland.lua").read_text()
        if "BEGIN omarchy-zwift" in hypr or "require(" in hypr:
            fail("marked Zwift block remains:\n" + hypr)
        if "keep = 1" not in hypr or "keep = 2" not in hypr:
            fail("config around the marked block was removed:\n" + hypr)
    finally:
        shutil.rmtree(work)


def case_cancel():
    work = Path(tempfile.mkdtemp(prefix="omarchy-zwift-qa-"))
    try:
        home, link = prepare(work, "hyprland-inline.lua")
        rc, output, log = invoke(
            work,
            home,
            link,
            [str(ROOT / "install.sh"), "--uninstall"],
            "no\n",
        )
        if rc != 0:
            fail("cancel exited " + str(rc) + "\n" + output)
        if not (home / ".local/share/zwift/ZwiftApp.exe").is_file():
            fail("cancel removed the game")
        if "wineserver" in log or "sudo " in log:
            fail("cancel still changed the install:\n" + log)
    finally:
        shutil.rmtree(work)


def case_refuses_while_running():
    work = Path(tempfile.mkdtemp(prefix="omarchy-zwift-qa-"))
    try:
        home, link = prepare(work, "hyprland-inline.lua")
        rc, output, log = invoke(
            work, home, link, [str(ROOT / "uninstall.sh")], "", running=True
        )
        if rc == 0 or "Quit Zwift" not in output:
            fail("a running game was not refused:\n" + output)
        if not (home / ".local/share/zwift/ZwiftApp.exe").is_file():
            fail("refusal removed the game")
        if log.strip():
            fail("refusal still ran removal:\n" + log)
    finally:
        shutil.rmtree(work)


def case_drops_package_only():
    work = Path(tempfile.mkdtemp(prefix="omarchy-zwift-qa-"))
    try:
        home, link = prepare(work, "hyprland-inline.lua")
        rc, output, log = invoke(
            work,
            home,
            link,
            [str(ROOT / "uninstall.sh")],
            "yes\nno\n",
            package=True,
        )
        if rc != 0:
            fail("package removal exited " + str(rc) + "\n" + output)
        if "drop zwift-bootstrap-bin" not in log:
            fail("zwift-bootstrap-bin was not removed:\n" + log)
        if "wine-staging" in log or "winetricks" in log or "cabextract" in log:
            fail("a Wine package was named in the removal log:\n" + log)
    finally:
        shutil.rmtree(work)


def main():
    watched = [
        REAL_HOME / ".local/share/zwift",
        REAL_HOME / ".local/share/zwift-wine",
        REAL_HOME / ".local/share/applications/zwift.desktop",
        REAL_HOME / ".cache/zwift",
        REAL_HOME / ".cache/omarchy-zwift",
        REAL_HOME / ".config/hypr/hyprland.lua",
        REAL_HOME / ".config/hypr/apps/zwift.lua",
        REAL_HOME / "Documents/Zwift",
        REAL_HOME / ".local/bin/zwift-start",
        Path("/usr/bin/zwift-bootstrap"),
        Path("/usr/share/omarchy/bin/omarchy-install-gaming-zwift"),
    ]
    before = [snapshot(path) for path in watched]
    case_keeps_rides()
    case_deletes_rides()
    case_cancel()
    case_refuses_while_running()
    case_drops_package_only()
    after = [snapshot(path) for path in watched]
    if before != after:
        fail("a real Zwift path changed during the tests")


if __name__ == "__main__":
    main()
