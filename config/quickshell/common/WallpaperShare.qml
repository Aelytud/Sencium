pragma ComponentBehavior: Bound
import Quickshell.Io

Process {
    id: share
    required property string backend
    signal notice(string message, bool failed)

    function copy(wallpaper) {
        if (!wallpaper || running) return
        command = [backend, "share", String(wallpaper)]
        running = true
    }

    stdout: StdioCollector { id: result }
    stderr: StdioCollector { id: errorText }
    onExited: code => share.notice((code ? errorText.text : result.text).trim()
                                  || (code ? "Could not copy wallpaper" : "Copied"), code !== 0)
}
