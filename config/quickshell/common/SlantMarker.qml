// The small leaning block that marks toasts, prompts and errors.
// `skew: 0` stands it upright.
import QtQuick

Rectangle {
    id: marker
    property real skew: 0.24
    width: 6
    height: 11
    color: "#fafafa"
    antialiasing: true
    transform: Matrix4x4 {
        matrix: Qt.matrix4x4(1, -marker.skew, 0, marker.height * marker.skew * 0.55,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1)
    }
}
