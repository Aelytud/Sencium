// An image that fades in when it had to be loaded and is there at once when it
// is still in memory. Set `strength` instead of `opacity`.
import QtQuick

Image {
    id: image

    property real strength: 1
    property real shown: status === Image.Ready ? 1 : 0

    asynchronous: true
    fillMode: Image.PreserveAspectCrop
    opacity: strength * shown

    Behavior on shown {
        // Only on the way in; a changed source must not leave a ghost
        enabled: image.status === Image.Ready
        NumberAnimation { duration: 260; easing.type: Easing.InOutQuad }
    }
}
