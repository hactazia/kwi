// SPDX-FileCopyrightText: 2021 Felipe Kinoshita <kinofhek@gmail.com>
// SPDX-FileCopyrightText: 2023 Michael Lang <criticaltemp@protonmail.com>
// SPDX-FileCopyrightText: 2025 Devin Lin <devin@kde.org>
// SPDX-FileCopyrightText: 2026 Kwi contributors
// SPDX-License-Identifier: LGPL-2.0-or-later

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import QtQuick.Templates as T
import org.kde.ki18n
import org.kde.kirigami as Kirigami
import org.kde.kwi
import org.kde.kwi.terminal as Terminal

Controls.TabButton {
    id: control

    required property int index
    required property TerminalSession session
    property bool showStatusIcons: true
    property bool draggable: false
    property bool dragging: false
    // custom-arch : couleur du terminal pour l'onglet actif
    property color terminalColor: "black"
    // custom-arch : couleur du texte du terminal (texte de l'onglet actif)
    property color terminalForeground: Kirigami.Theme.textColor
    property real terminalOpacity: 1
    // custom-arch : texte du terminal sur l'onglet actif, texte du thème sinon
    readonly property color titleColor: control.checked ? control.terminalForeground : Kirigami.Theme.textColor
    // custom-arch : retrait haut/bas des onglets (façon barre des tâches)
    property real tabTopInset: 4
    property real tabBottomInset: 4
    // custom-arch : écart latéral autour de l'onglet actif
    property real tabSideInset: 3
    readonly property bool dragGestureActive: tabDrag.active
    readonly property string monitoringDescription: session.monitorActivity && session.monitorSilence ? KI18n.i18nc("@info:tooltip", "Monitoring activity and silence") : session.monitorActivity ? KI18n.i18nc("@info:tooltip", "Monitoring activity") : session.monitorSilence ? KI18n.i18nc("@info:tooltip", "Monitoring silence") : ""
    readonly property bool hasProgress: !session.finished && session.progressState !== Terminal.Session.None
    readonly property string progressDescription: {
        if (!hasProgress)
            return "";

        switch (session.progressState) {
        case Terminal.Session.Normal:
            return session.progressPercent >= 0 ? KI18n.i18nc("@info:tooltip", "Progress: %1%", session.progressPercent) : KI18n.i18nc("@info:tooltip", "In progress");
        case Terminal.Session.Error:
            return session.progressPercent >= 0 ? KI18n.i18nc("@info:tooltip", "Error: %1%", session.progressPercent) : KI18n.i18nc("@info:tooltip", "Error");
        case Terminal.Session.Indeterminate:
            return KI18n.i18nc("@info:tooltip", "In progress");
        case Terminal.Session.Paused:
            return session.progressPercent >= 0 ? KI18n.i18nc("@info:tooltip", "Paused: %1%", session.progressPercent) : KI18n.i18nc("@info:tooltip", "Paused");
        default:
            return "";
        }
    }

    // custom-arch : largeur minimale pour afficher un vrai début de titre plutôt
    // qu'une simple ellipse ; en dessous, on n'affiche que l'icône.
    TextMetrics {
        id: ellipsisMetrics
        font: control.font
        text: "…"
    }
    TextMetrics {
        id: charMetrics
        font: control.font
        text: "x"
    }
    readonly property real minTitleWidth: ellipsisMetrics.advanceWidth + charMetrics.advanceWidth

    signal closeRequested
    signal contextRequested
    signal renameRequested
    signal dragRequested(point hotSpot, point scenePosition)
    signal dragMoved(point scenePosition)
    signal dragReleased(bool accepted)
    signal navigationRequested(int key)

    objectName: "terminalTab" + index

    // Avoid painting the title twice with qqc2-desktop-style.
    // HACK: Union's QWidget style skips tab frames with empty native text.
    // Keep one space until it paints frames without native text or icons.
    text: " "
    // custom-arch : mêmes marges actif/inactif pour que le contenu ne bouge pas
    // quand l'onglet change d'état (seul le fond change de forme).
    leftPadding: Kirigami.Units.smallSpacing * 4
    rightPadding: leftPadding
    topPadding: Kirigami.Units.smallSpacing
    bottomPadding: Kirigami.Units.smallSpacing
    implicitWidth: Math.max(implicitBackgroundWidth + leftInset + rightInset, implicitContentWidth + leftPadding + rightPadding)
    // Reserve progress space even when hidden to keep the tab height stable.
    implicitHeight: Math.max(implicitBackgroundHeight + topInset + bottomInset, implicitContentHeight + topPadding + bottomPadding, titleLabel.implicitHeight + 2 * (progress.height + progress.frameMargin) + Kirigami.Units.smallSpacing / 2)
    Accessible.role: Accessible.PageTab
    Accessible.name: session.attention ? KI18n.i18nc("@info:accessibility", "%1, needs attention", session.title) : session.hasUnreadOutput ? KI18n.i18nc("@info:accessibility", "%1, new output", session.title) : session.title
    Accessible.description: progressDescription
    Accessible.selected: checked

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Right || event.key === Qt.Key_Home || event.key === Qt.Key_End) {
            control.navigationRequested(event.key);
            event.accepted = true;
        }
    }

    // custom-arch : l'onglet actif est raccordé au terminal avec des coins
    // supérieurs arrondis et un léger retrait latéral ; les onglets inactifs
    // sont des tuiles avec un retrait haut/bas.
    background: Canvas {
        id: tabShape

        x: 0
        y: 0
        width: control.width
        height: control.height
        rotation: control.Controls.TabBar.position === Controls.TabBar.Footer ? 180 : 0

        Connections {
            target: control
            function onCheckedChanged() { tabShape.requestPaint(); }
            function onHoveredChanged() { tabShape.requestPaint(); }
            function onPressedChanged() { tabShape.requestPaint(); }
            function onTerminalColorChanged() { tabShape.requestPaint(); }
            function onTerminalOpacityChanged() { tabShape.requestPaint(); }
            function onTabTopInsetChanged() { tabShape.requestPaint(); }
            function onTabBottomInsetChanged() { tabShape.requestPaint(); }
            function onTabSideInsetChanged() { tabShape.requestPaint(); }
        }

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);

            const w = control.width;
            const h = control.height;

            const top = control.tabTopInset;
            const inset = control.tabSideInset;
            const x = inset;
            const tw = w - 2 * inset;
            const r = Math.min(7, tw / 2);

            function tabPath(): void {
                ctx.beginPath();
                ctx.moveTo(x, h);
                ctx.lineTo(x, top + r);
                ctx.quadraticCurveTo(x, top, x + r, top);
                ctx.lineTo(x + tw - r, top);
                ctx.quadraticCurveTo(x + tw, top, x + tw, top + r);
                ctx.lineTo(x + tw, h);
                ctx.closePath();
            }

            if (control.checked) {
                // Onglet actif : coins supérieurs arrondis, raccordé au terminal,
                // avec un retrait latéral pour laisser un gap avec les autres.
                ctx.save();
                ctx.shadowColor = Qt.rgba(0, 0, 0, 0.35);
                ctx.shadowBlur = 6;
                ctx.shadowOffsetY = 2;
                ctx.fillStyle = Qt.rgba(control.terminalColor.r, control.terminalColor.g, control.terminalColor.b, control.terminalOpacity);
                tabPath();
                ctx.fill();
                ctx.restore();
            } else if (control.hovered || control.pressed) {
                // Bouton flottant, détaché du bas (contraste avec le terminal).
                const tint = Kirigami.Theme.textColor;
                ctx.fillStyle = Qt.rgba(tint.r, tint.g, tint.b, control.pressed ? 0.17 : 0.10);
                const tr = 6;
                const th = h - top - control.tabBottomInset;
                ctx.beginPath();
                ctx.moveTo(x + tr, top);
                ctx.lineTo(x + tw - tr, top);
                ctx.quadraticCurveTo(x + tw, top, x + tw, top + tr);
                ctx.lineTo(x + tw, top + th - tr);
                ctx.quadraticCurveTo(x + tw, top + th, x + tw - tr, top + th);
                ctx.lineTo(x + tr, top + th);
                ctx.quadraticCurveTo(x, top + th, x, top + th - tr);
                ctx.lineTo(x, top + tr);
                ctx.quadraticCurveTo(x, top, x + tr, top);
                ctx.closePath();
                ctx.fill();
            }
        }
    }

    contentItem: RowLayout {
        spacing: Kirigami.Units.smallSpacing

        // custom-arch : icône de l'application + pastille d'état.
        Item {
            id: iconBox

            // custom-arch : icône de l'application en cours (ou du shell) à gauche
            // du titre ; les icônes de statut (attention, erreur…) priment.
            readonly property string appIcon: control.session.applicationIconName
            readonly property bool hasStatusIcon: control.showStatusIcons && control.session.iconName.length > 0

            visible: hasStatusIcon || appIcon.length > 0
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small

            Kirigami.Icon {
                objectName: "terminalTabIcon" + control.index
                anchors.fill: parent
                source: iconBox.hasStatusIcon ? control.session.iconName : iconBox.appIcon
                Kirigami.Theme.textColor: titleLabel.color
            }

            // custom-arch : pastille d'état, en bas à droite de l'icône du programme.
            //  - commande en cours      : pastille grise qui clignote lentement
            //  - commande réussie       : pastille bleue fixe tant que l'onglet
            //    n'est pas réactivé (session.attention, remis à zéro au focus)
            //  - commande en échec      : pastille rouge fixe (code de sortie non nul)
            Rectangle {
                id: stateDot

                objectName: "terminalTabDot" + control.index
                readonly property bool working: control.session.busy
                readonly property bool done: control.session.attention && !control.checked
                readonly property bool failed: control.session.lastCommandExitCode !== 0

                visible: working || done
                width: Math.round(Kirigami.Units.iconSizes.small / 1.6)
                height: width
                radius: width / 2
                color: working ? Kirigami.Theme.disabledTextColor
                               : failed ? Kirigami.Theme.negativeTextColor
                                        : Kirigami.Theme.highlightColor
                border.width: 1
                border.color: control.checked ? control.terminalColor : Kirigami.Theme.backgroundColor
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.rightMargin: -2
                anchors.bottomMargin: -2

                SequentialAnimation {
                    running: stateDot.working
                    loops: Animation.Infinite
                    NumberAnimation { target: stateDot; property: "opacity"; from: 1; to: 0.25; duration: 900 }
                    NumberAnimation { target: stateDot; property: "opacity"; from: 0.25; to: 1; duration: 900 }
                    onStopped: stateDot.opacity = 1
                }
            }
        }

        Controls.Label {
            id: titleLabel

            objectName: "terminalTabLabel" + control.index
            Layout.fillWidth: true
            text: control.session.title
            font: control.font
            color: control.titleColor
            textFormat: Text.PlainText
            elide: Text.ElideRight
            // custom-arch : pas de "…" seul, on passe en icône seule.
            opacity: titleLabel.width >= control.minTitleWidth ? 1 : 0

            states: State {
                when: control.session.hasUnreadOutput
                PropertyChanges {
                    // HACK: Use a 50/50 blend of normal and active text colors. This works
                    // around many (especially light) color schemes not providing pleasing
                    // contrast between `activeTextColor` and the background. It's not great
                    // to let the color schemes get away with this, but it's pragmatic for
                    // now. On the back of Union theming, we may revisit tab button theming
                    // later on and perhaps move toward background effects.
                    titleLabel.color: Qt.tint(control.titleColor, Qt.alpha(titleLabel.Kirigami.Theme.activeTextColor, 0.5))
                }
            }
        }

        TabCloseButton {
            id: closeButton

            objectName: "closeTerminalTab" + control.index
            Kirigami.MnemonicData.enabled: false

            readonly property string closeLabel: KI18n.i18nc("@action:button", "Close %1", control.session.title)

            Layout.alignment: Qt.AlignVCenter
            selected: control.checked
            tabHovered: control.hovered
            textColor: control.titleColor
            // Match QTabBar by leaving keyboard access to the Close Tab action.
            focusPolicy: Qt.NoFocus

            // A terminal title's ampersands must not create Qt button shortcuts.
            text: closeLabel.replace(/&/g, "&&")
            Accessible.name: closeLabel
            onClicked: control.closeRequested()

            Controls.ToolTip.text: TextFormatting.plainTextToHtml(closeLabel)
            Controls.ToolTip.visible: hovered
            Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
    }

    T.ProgressBar {
        id: progress

        readonly property real frameMargin: 2

        objectName: "terminalTabProgress" + control.index
        y: control.Controls.TabBar.position === Controls.TabBar.Footer ? frameMargin : control.height - height - frameMargin
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: control.leftPadding
        anchors.rightMargin: control.rightPadding
        height: Kirigami.Units.smallSpacing
        visible: control.hasProgress
        from: 0
        to: 100
        value: Math.max(0, control.session.progressPercent)
        indeterminate: control.hasProgress && (control.session.progressState === Terminal.Session.Indeterminate || (control.session.progressPercent < 0 && control.session.progressState !== Terminal.Session.Paused))
        Accessible.name: control.session.title
        Accessible.description: control.progressDescription
        palette.highlight: control.session.progressState === Terminal.Session.Error ? control.Kirigami.Theme.negativeTextColor : control.session.progressState === Terminal.Session.Paused ? control.Kirigami.Theme.neutralTextColor : control.Kirigami.Theme.highlightColor

        background: Rectangle {
            color: progress.palette.highlight
            opacity: 0.3
        }

        contentItem: Item {
            id: progressContent

            clip: progress.indeterminate
            scale: progress.mirrored ? -1 : 1

            Rectangle {
                property real phase: 0

                x: progress.indeterminate ? (progressContent.width + width) * phase - width : 0
                width: progressContent.width * (progress.indeterminate ? 0.25 : progress.position)
                height: progressContent.height
                color: progress.palette.highlight

                NumberAnimation on phase {
                    from: 0
                    to: 1
                    duration: 1200
                    loops: Animation.Infinite
                    running: progress.visible && progress.indeterminate
                }
            }
        }
    }

    DragHandler {
        id: tabDrag

        target: null
        enabled: control.draggable
        acceptedButtons: Qt.LeftButton
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

        onActiveChanged: {
            if (active && !closeButton.contains(closeButton.mapFromItem(control, centroid.pressPosition)))
                control.dragRequested(centroid.pressPosition, centroid.scenePosition);
        }

        onCentroidChanged: {
            if (active)
                control.dragMoved(centroid.scenePosition);
        }

        onGrabChanged: transition => {
            if (transition === PointerDevice.UngrabExclusive)
                control.dragReleased(true);
        }

        onCanceled: control.dragReleased(false)
    }

    TapHandler {
        acceptedButtons: Qt.MiddleButton

        onTapped: control.closeRequested()
    }

    TapHandler {
        acceptedButtons: Qt.RightButton

        onTapped: control.contextRequested()
    }

    TapHandler {
        onDoubleTapped: control.renameRequested()
    }

    opacity: dragging ? 0.6 : 1

    Controls.ToolTip {
        objectName: "terminalTabToolTip" + control.index
        text: TextFormatting.plainTextToHtml(control.session.title + (control.progressDescription.length > 0 ? "\n" + control.progressDescription : "") + (control.monitoringDescription.length > 0 ? "\n" + control.monitoringDescription : ""))
        visible: control.hovered && !closeButton.hovered && (titleLabel.truncated || control.progressDescription.length > 0 || control.monitoringDescription.length > 0)
        delay: Kirigami.Units.toolTipDelay
    }
}
