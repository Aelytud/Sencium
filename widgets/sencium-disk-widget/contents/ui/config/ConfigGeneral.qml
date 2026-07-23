import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Kirigami.FormLayout {
    property alias cfg_mountPoint: mountPointField.text

    QQC2.TextField {
        id: mountPointField
        Kirigami.FormData.label: i18n("Mountpoint:")
        placeholderText: "/"
    }

    QQC2.Label {
        text: i18n("Beispiele: /  ·  /home  ·  /mnt/data")
        opacity: 0.6
        font.pointSize: Kirigami.Theme.smallFont.pointSize
    }
}
