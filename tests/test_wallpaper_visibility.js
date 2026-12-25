// Run the production KWin script with simulated monitor and window events.
const assert = require("node:assert/strict")
const fs = require("node:fs")
const vm = require("node:vm")
const path = require("node:path")
let outputs, updates = 0
let windows = []
const left = {name: "DP-1", x: 0, y: 0, width: 1920, height: 1080}
const right = {...left, name: "HDMI-A-1", x: 1920}
const workspace = {
    screens: [left, right], currentDesktop: 1, currentActivity: "a",
    clientArea: (_, screen) => screen,
    windowList: () => windows,
    windowAdded: {connect() {}}
}
const ctx = vm.createContext({workspace, KWin: {}, callDBus(...args) {
    assert.equal(args.at(-2), "Outputs")
    outputs = JSON.parse(args.at(-1))
    updates++
}})
vm.runInContext(fs.readFileSync(path.join(__dirname, "../config/kde/wallpaper-visibility.js"), "utf8"), ctx)
function win(frameGeometry) {
    return {normalWindow: true, opacity: 1, desktops: [], activities: [], frameGeometry}
}
function check(a, b) {
    ctx.refresh()
    assert.deepEqual(outputs, {[left.name]: a, [right.name]: b})
}
check(true, true)
assert.equal(updates, 1)
windows = [win(left)]
check(false, true)
windows = [win(right)]
check(true, false)
windows = [win(left), win({...right, width: 960}), win({...right, x: 2880, width: 960})]
check(false, false)
windows[0].minimized = true
check(true, false)
windows[0].minimized = false
windows[0].desktops = [2]
check(true, false)
workspace.currentDesktopForScreen = screen => screen === left ? 2 : 1
check(false, false)
windows[0].activities = ["b"]
check(true, false)
workspace.currentActivity = "b"
check(false, false)
workspace.showingDesktop = true
check(true, true)
workspace.showingDesktop = false
windows = [{...win(left), resourceClass: "quickshell"}, {...win(right), dock: true}]
check(true, true)
windows = [win({...left, width: 3840})]
check(false, false)
windows[0].opacity = 0.8
check(true, true)
workspace.screens = [right]
ctx.refresh()
assert.deepEqual(outputs, {[right.name]: true})
workspace.screens = []
ctx.refresh()
assert.deepEqual(outputs, {})
