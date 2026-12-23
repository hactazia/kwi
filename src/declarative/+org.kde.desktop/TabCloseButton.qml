// SPDX-FileCopyrightText: 2026 Eike Hein <hein@kde.org>
// SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL

import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// custom-arch : croix d'onglet — pastille rouge au survol, croix à 75 %
// dans la couleur du fond de fenêtre système (blanche en thème clair, noire en
// thème sombre), visible sur l'onglet actif ou quand l'onglet est survolé.
T.ToolButton {
    id: control

    property bool selected: false
    // custom-arch : l'onglet parent est survolé
    property bool tabHovered: false
    // custom-arch : couleur de la croix au repos (texte de l'onglet : texte du
    // terminal sur l'onglet actif, texte du thème ailleurs)
    property color textColor: Kirigami.Theme.textColor
    // custom-arch : couleurs du système (pas celles du terminal)
    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.Window

    implicitWidth: Kirigami.Units.iconSizes.small
    implicitHeight: implicitWidth
    hoverEnabled: true
    focusPolicy: Qt.NoFocus

    background: Rectangle {
        anchors.fill: parent
        radius: width / 2
        // custom-arch : rouge au survol, comme la décoration et Firefox
        color: control.down ? "#b96b6e" : control.hovered ? "#e5484d" : "transparent"
        Behavior on color { ColorAnimation { duration: 100 } }
    }

    contentItem: Item {
        Kirigami.Icon {
            anchors.centerIn: parent
            source: "window-close"
            // custom-arch : sur la pastille rouge, la couleur du fond de
            // fenêtre système ; au repos, celle du texte de l'onglet
            color: control.hovered || control.down ? Kirigami.Theme.backgroundColor : control.textColor
            // custom-arch : croix cachée sur un onglet inactif non survolé
            opacity: control.selected || control.tabHovered || control.hovered ? 1 : 0
            width: Math.round(Kirigami.Units.iconSizes.small * 0.75)
            height: width
            Behavior on opacity { NumberAnimation { duration: 90 } }
        }
    }
}
