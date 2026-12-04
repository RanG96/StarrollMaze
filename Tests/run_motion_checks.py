"""Run the production gravity conversion with directional fixtures on macOS.

UIKit is unavailable on macOS, so only its orientation case names are stubbed.
The conversion itself is extracted unchanged from GameModel.swift.
"""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / 'BalanceMaze/GameModel.swift').read_text()
start = source.index('                switch self.orientation {')
end = source.index('                self.hasSample = true', start)
conversion = source[start:end].replace('self.orientation', 'orientation').replace('self.rawGravity', 'result')

harness = '''import Foundation
import CoreGraphics
enum Orientation { case portrait, portraitUpsideDown, landscapeLeft, landscapeRight }
func convert(_ x: Double, _ y: Double, _ orientation: Orientation) -> CGPoint {
    let gravity = (x: x, y: y)
    var result = CGPoint.zero
''' + conversion + '''
    return result
}
// Device-axis gravity when the screen's right / top edge is lowered.
// UIInterfaceOrientation landscape names are opposite to UIDeviceOrientation.
let fixtures: [(Orientation, Double, Double, Double, Double)] = [
    (.portrait, 0.3, 0, 0.3, 0),
    (.portrait, 0, 0.3, 0, 0.3),
    (.portraitUpsideDown, -0.3, 0, 0.3, 0),
    (.portraitUpsideDown, 0, -0.3, 0, 0.3),
    (.landscapeLeft, 0, 0.3, 0.3, 0),
    (.landscapeLeft, -0.3, 0, 0, 0.3),
    (.landscapeRight, 0, -0.3, 0.3, 0),
    (.landscapeRight, 0.3, 0, 0, 0.3),
]
var failures = 0
for (orientation, x, y, expectedX, expectedY) in fixtures {
    for sign in [1.0, -1.0] {
        let actual = convert(x * sign, y * sign, orientation)
        if abs(actual.x - expectedX * sign) > 1e-10 || abs(actual.y - expectedY * sign) > 1e-10 {
            print("FAIL: \\(orientation), gravity=(\\(x * sign), \\(y * sign)), actual=\\(actual)")
            failures += 1
        }
    }
}
guard failures == 0 else { exit(1) }
print("PASS: 16 tilt direction checks across all four interface orientations")
'''
with tempfile.TemporaryDirectory(prefix='maze-motion-') as temporary:
    path = Path(temporary) / 'MotionChecks.swift'
    path.write_text(harness)
    subprocess.run(['swift', '-module-cache-path', '/tmp/migong-module-cache', str(path)], check=True)
