// SPDX-FileCopyrightText: 2026 Eike Hein <hein@kde.org>
// SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL

import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// custom-arch : croix d'onglet visible (couleur du texte), pastille blanche au survol.
T.ToolButton {
    id: control

    property bool selected: false
    // custom-arch : couleur de la croix au repos (celle du texte de l'onglet)
    property color textColor: Kirigami.Theme.textColor

    implicitWidth: Kirigami.Units.iconSizes.small
    implicitHeight: implicitWidth
    hoverEnabled: true
    focusPolicy: Qt.NoFocus

    background: Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: control.down ? "#e6e6e6" : control.hovered ? "#ffffff" : "transparent"
        Behavior on color { ColorAnimation { duration: 100 } }
    }

    contentItem: Item {
        Kirigami.Icon {
            anchors.centerIn: parent
            source: "window-close"
            // custom-arch : croix toujours visible, sombre sur la pastille blanche
            color: control.hovered || control.down ? Qt.rgba(0, 0, 0, 0.85) : control.textColor
            opacity: 1
            width: Math.round(Kirigami.Units.iconSizes.small * 0.75)
            height: width
            Behavior on color { ColorAnimation { duration: 100 } }
        }
    }
}
