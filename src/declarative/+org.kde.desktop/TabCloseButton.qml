// SPDX-FileCopyrightText: 2026 Eike Hein <hein@kde.org>
// SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL

import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// custom-arch : croix d'onglet visible, survol rouge façon Windows Terminal.
T.ToolButton {
    id: control

    property bool selected: false

    implicitWidth: Kirigami.Units.iconSizes.small
    implicitHeight: implicitWidth
    hoverEnabled: true
    focusPolicy: Qt.NoFocus

    background: Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: control.down ? "#a32216" : control.hovered ? "#c42b1c" : "transparent"
        Behavior on color { ColorAnimation { duration: 100 } }
    }

    contentItem: Item {
        Kirigami.Icon {
            anchors.centerIn: parent
            source: "window-close"
            color: control.hovered || control.down ? "#ffffff" : Kirigami.Theme.textColor
            opacity: control.hovered || control.down ? 1 : 0.7
            width: Math.round(Kirigami.Units.iconSizes.small * 0.75)
            height: width
            Behavior on opacity { NumberAnimation { duration: 90 } }
        }
    }
}
