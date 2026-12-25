pragma ComponentBehavior: Bound
import QtQuick
import QtMultimedia

AudioOutput {
    required property var audio
    required property bool current
    volume: current && audio.preview && audio.canPreview ? audio.volume / 100 : 0
    muted: volume <= 0
    Behavior on volume {
        NumberAnimation {
            duration: 110
            easing.type: Easing.InOutSine
        }
    }
}
