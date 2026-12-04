"""Compile SpriteKit scene checks without starting a simulator.
Usage: python3 Tests/run_physics_checks.py [--run <booted-simulator-UDID>]
Running is explicit opt-in; collision feel still requires device testing.
"""
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
device = None
if len(sys.argv) == 3 and sys.argv[1] == '--run':
    device = sys.argv[2]
elif len(sys.argv) != 1:
    raise SystemExit(__doc__)
sdk = subprocess.check_output(['xcrun', '--sdk', 'iphonesimulator', '--show-sdk-path'], text=True).strip()
with tempfile.TemporaryDirectory(prefix='maze-physics-') as temporary:
    app = Path(temporary) / 'MazePhysicsChecks.app'
    app.mkdir()
    (app / 'Info.plist').write_bytes(plistlib.dumps({
        'CFBundleIdentifier': 'studio.zhangjian.PhysicsChecks',
        'CFBundleExecutable': 'MazePhysicsChecks', 'CFBundlePackageType': 'APPL',
        'CFBundleName': 'Physics Checks', 'CFBundleVersion': '1',
        'CFBundleShortVersionString': '1', 'MinimumOSVersion': '17.0', 'LSRequiresIPhoneOS': True,
    }))
    sources = ['BalanceMaze/Maze.swift', 'BalanceMaze/MazeLevel.swift', 'BalanceMaze/MazeTheme.swift',
               'BalanceMaze/MazeScene.swift', 'BalanceMaze/Palette.swift', 'Tests/PhysicsChecks.swift']
    subprocess.run(['xcrun', '--sdk', 'iphonesimulator', 'swiftc', '-module-cache-path',
                    '/tmp/migong-ios-test-cache', '-sdk', sdk, '-target', 'arm64-apple-ios17.0-simulator',
                    *sources, '-o', str(app / 'MazePhysicsChecks')], cwd=root, check=True)
    # The scene loads level artwork and marble sprites by name, so the catalog must ship too.
    subprocess.run(['xcrun', 'actool', 'BalanceMaze/Assets.xcassets', '--compile', str(app),
                    '--platform', 'iphonesimulator', '--minimum-deployment-target', '17.0',
                    '--output-partial-info-plist', str(Path(temporary) / 'assets.plist')],
                   cwd=root, check=True, stdout=subprocess.DEVNULL)
    print('PASS: SpriteKit scene checks compile for iOS; not executed')
    if device:
        subprocess.run(['xcrun', 'simctl', 'spawn', device, str(app / 'MazePhysicsChecks')], check=True)
