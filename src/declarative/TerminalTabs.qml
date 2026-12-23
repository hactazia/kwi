// SPDX-FileCopyrightText: 2026 Kwi contributors
// SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.ki18n
import org.kde.kirigami as Kirigami
import org.kde.kwi

RowLayout {
    id: root

    required property SessionModel sessions
    property WindowManager dragController: null
    property int position: Controls.TabBar.Header
    property real outerPadding: 0
    property bool showStatusIcons: true
    property color barColor: Kirigami.Theme.backgroundColor
    property color terminalColor: "black"
    property color terminalForeground: Kirigami.Theme.textColor
    property real terminalOpacity: 1
    // custom-arch : retrait haut/bas des onglets (façon barre des tâches)
    property real tabTopInset: 4
    property real tabBottomInset: 4
    // custom-arch : écart latéral autour de l'onglet actif
    property real activeTabSideInset: 3
    readonly property int count: tabBar.count
    readonly property int currentIndex: sessions.currentIndex

    // custom-arch : largeurs d'onglets variables. L'onglet courant a la priorité
    // quand la place manque ; les autres se partagent le reste.
    readonly property real tabMinWidth: Kirigami.Units.gridUnit * 3
    readonly property real tabMaxWidth: Math.round(Kirigami.Units.gridUnit * 14)
    // custom-arch : petit gap au début de la liste, écart entre onglets réduit.
    readonly property real tabSpacing: Kirigami.Units.smallSpacing / 2
    readonly property real tabLeadingPadding: Kirigami.Units.smallSpacing
    readonly property real tabAreaWidth: Math.max(0,
        width - tabLeadingPadding - Math.max(0, count - 1) * tabSpacing)
    readonly property real uniformTabWidth: Math.max(tabMinWidth,
        Math.min(tabMaxWidth, tabAreaWidth / Math.max(1, count)))
    readonly property real activeTabWidth: {
        if (count <= 0 || uniformTabWidth >= tabMaxWidth)
            return tabMaxWidth;

        const fit = tabAreaWidth - Math.max(0, count - 1) * tabMinWidth;
        if (fit >= tabMaxWidth)
            return tabMaxWidth;
        if (fit >= uniformTabWidth)
            return fit;

        // Trop d'onglets pour tout faire tenir : on priorise l'onglet courant.
        return tabMaxWidth;
    }
    readonly property real inactiveTabWidth: {
        if (count <= 1)
            return tabMaxWidth;

        const remaining = Math.max(0, tabAreaWidth - activeTabWidth);
        return Math.max(tabMinWidth, Math.min(tabMaxWidth, remaining / (count - 1)));
    }
    readonly property real naturalWidth: Math.max(tabMinWidth,
        tabLeadingPadding + count * tabMaxWidth + Math.max(0, count - 1) * tabSpacing)
    readonly property ListView view: tabBar.contentItem as ListView
    readonly property bool overflowing: {
        if (count <= 0)
            return false;
        const contentWidth = tabLeadingPadding + activeTabWidth + Math.max(0, count - 1) * inactiveTabWidth
            + Math.max(0, count - 1) * tabSpacing;
        return contentWidth > width + 0.5;
    }

    // Clip the selected tab's frame opening to the scrolled viewport.
    readonly property real viewportLeft: tabBar.x + view.x
    readonly property real currentTabX: {
        const current = tabBar.currentItem;

        if (!current)
            return 0;

        return dragHelper.local && dragHelper.tab === current ? dragHelper.tabX : current.x - view.contentX;
    }
    readonly property real selectedTabLeft: viewportLeft + Math.max(0, Math.min(view.width, currentTabX))
    readonly property real selectedTabRight: viewportLeft + Math.max(0, Math.min(view.width, currentTabX + (tabBar.currentItem ? tabBar.currentItem.width : 0)))

    // originX remains the content's left edge in right-to-left layouts.
    readonly property real occupiedLeft: view.originX - view.contentX
    readonly property real occupiedRight: occupiedLeft + view.contentWidth

    signal activated(int index)
    signal contextRequested(TerminalSession session)
    signal renameRequested(int index)
    signal newTabRequested
    signal windowDragRequested
    signal windowToggleMaximizeRequested

    objectName: "terminalTabs"
    spacing: 0

    onEnabledChanged: {
        if (!enabled && dragHelper.local)
            dragHelper.finish(Qt.IgnoreAction);
    }

    // The drag must survive removal of its source tab delegate.
    Item {
        id: dragHelper

        objectName: "terminalTabDrag"
        visible: false

        property string token: ""
        property var preview: null
        property TerminalTabButton tab: null
        property point hotSpot
        property point pointerPosition
        property bool exporting: false
        readonly property bool local: tab !== null && !exporting
        readonly property real tabX: tab ? Math.max(0, Math.min(root.view.width - tab.width, pointerPosition.x - hotSpot.x)) : 0

        onTabChanged: {
            if (!tab && token.length > 0 && !exporting)
                finish(Qt.IgnoreAction);
        }

        Drag.source: dragHelper
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.MoveAction
        Drag.proposedAction: Qt.MoveAction
        Drag.mimeData: ({ "application/x-kwi-terminal-tab": token })

        Drag.onDragFinished: action => finish(action)

        function finish(action: int): void {
            root.dragController.finishTabDrag(token, action);
            token = "";
            tab = null;
            exporting = false;
            dragHelper.Drag.imageSource = "";
            preview = null;
        }

        function start(button: Item, session: TerminalSession, hotSpot: point, scenePosition: point): void {
            const token = root.dragController.beginTabDrag(root.sessions, session);

            if (token.length === 0)
                return;

            dragHelper.token = token;
            dragHelper.hotSpot = hotSpot;
            tab = button;
            move(scenePosition);
        }

        function release(button: Item, accepted: bool): void {
            if (tab !== button || !local)
                return;

            const dropped = accepted && root.dragController.dropTab(token, root.sessions, tabDrop.insertionIndex);
            finish(dropped ? Qt.MoveAction : Qt.IgnoreAction);
        }

        function move(scenePosition: point): void {
            if (!local)
                return;

            pointerPosition = root.view.mapFromItem(null, scenePosition);
            const centerX = pointerPosition.x - hotSpot.x + tab.width / 2;
            const centerY = pointerPosition.y - hotSpot.y + tab.height / 2;
            const margin = 2 * tab.height;

            if (centerX >= 0 && centerX <= root.view.width && centerY >= -margin && centerY <= root.view.height + margin)
                return;

            exporting = true;
            tab.grabToImage(result => {
                if (!dragHelper.tab || !dragHelper.tab.dragGestureActive || !root.enabled) {
                    dragHelper.finish(Qt.IgnoreAction);
                    return;
                }

                dragHelper.preview = result;
                dragHelper.Drag.imageSource = result.url;
                dragHelper.Drag.hotSpot = dragHelper.hotSpot;
                dragHelper.Drag.active = true;
            });
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: dragHelper.local
        onActivated: dragHelper.finish(Qt.IgnoreAction)
    }

    function scrollTabs(distance: real): void {
        view.contentX = Math.max(view.originX, Math.min(view.originX + Math.max(0, view.contentWidth - view.width), view.contentX + distance));
    }

    component ScrollButton: Controls.ToolButton {
        id: scrollButton

        Kirigami.MnemonicData.enabled: false
        display: Controls.AbstractButton.IconOnly

        // custom-arch : bouton plat comme la barre des tâches
        background: Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: 6
            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b,
                           scrollButton.pressed ? 0.17 : scrollButton.hovered || scrollButton.down ? 0.10 : 0)
            border.width: 1
            border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b,
                                  scrollButton.hovered || scrollButton.down ? 0.07 : 0)
        }
    }

    Controls.TabBar {
        id: tabBar

        objectName: "terminalTabBar"
        // custom-arch : la partie vide de la barre déplace la fenêtre ;
        // le fond est géré par la barre d'outils (découpe sous l'onglet actif).
        background: MouseArea {
            acceptedButtons: Qt.LeftButton
            onPressed: root.windowDragRequested()
            onDoubleClicked: root.windowToggleMaximizeRequested()
            onWheel: wheel => {
                const delta = wheel.angleDelta.x !== 0 ? wheel.angleDelta.x : wheel.angleDelta.y;
                root.scrollTabs(-delta);
            }
        }
        // custom-arch : petit gap entre les onglets, comme la barre des tâches Plasma
        spacing: root.tabSpacing
        leftPadding: root.tabLeadingPadding
        rightPadding: 0
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.topMargin: position === Controls.TabBar.Header ? root.outerPadding : -root.outerPadding
        Layout.bottomMargin: -Layout.topMargin
        clip: true
        position: root.position
        currentIndex: root.sessions.currentIndex
        contentItem.objectName: "terminalTabList"
        Binding { target: root.view; property: "interactive"; value: false }
        // custom-arch : le style desktop n'applique pas TabBar.spacing au ListView ;
        // sans ça, un vide grandissant apparaît après le dernier onglet.
        Binding { target: root.view; property: "spacing"; value: tabBar.spacing }

        Binding {
            root.view.snapMode: ListView.NoSnap
        }

        // Guard the desktop style's height calculation while the Repeater is empty.
        contentItem.implicitHeight: tabBar.count > 0 && tabBar.itemAt(0) ? tabBar.itemAt(0).implicitHeight : 0

        // Fill the toolbar height without making implicitHeight depend on actual height.
        implicitHeight: Math.max(implicitBackgroundHeight + topInset + bottomInset, contentItem.implicitHeight + topPadding + bottomPadding)
        contentHeight: availableHeight



        function revealCurrent(): void {
            setCurrentIndex(root.sessions.currentIndex);

            // custom-arch : si tout tient, on reste collé à gauche (pas de décalage
            // résiduel qui créerait un vide entre le dernier onglet et le « + »).
            if (root.view.contentWidth <= root.view.width) {
                root.view.contentX = root.view.originX;
                return;
            }

            if (currentIndex >= 0)
                root.view.positionViewAtIndex(currentIndex, ListView.Contain);
        }

        function navigateTo(index: int): void {
            root.activated(index);
            const button = itemAt(index);

            if (button)
                button.forceActiveFocus(Qt.TabFocusReason);
        }

        // Ignore intermediate container indexes during model changes.
        onCurrentIndexChanged: Qt.callLater(revealCurrent)
        onCountChanged: Qt.callLater(revealCurrent)
        onWidthChanged: Qt.callLater(revealCurrent)

        Connections {
            target: root.sessions

            function onCurrentIndexChanged(): void {
                tabBar.revealCurrent();
            }
        }

        function navigateKey(key: int): bool {
            switch (key) {
            case Qt.Key_Left:
                navigateTo(Math.max(0, root.currentIndex - 1));
                break;
            case Qt.Key_Right:
                navigateTo(Math.min(root.count - 1, root.currentIndex + 1));
                break;
            case Qt.Key_Home:
                navigateTo(0);
                break;
            case Qt.Key_End:
                navigateTo(root.count - 1);
                break;
            default:
                return false;
            }

            return true;
        }

        Keys.onPressed: event => event.accepted = navigateKey(event.key)

        Repeater {
            model: root.sessions

            delegate: TerminalTabButton {
                id: tabButton

                width: tabButton.checked ? root.activeTabWidth : root.inactiveTabWidth
                height: tabBar.availableHeight
                showStatusIcons: root.showStatusIcons
                terminalColor: root.terminalColor
                terminalForeground: root.terminalForeground
                terminalOpacity: root.terminalOpacity
                tabTopInset: root.tabTopInset
                tabBottomInset: root.tabBottomInset
                tabSideInset: root.activeTabSideInset
                checked: index === root.sessions.currentIndex
                draggable: root.dragController !== null
                dragging: dragHelper.Drag.active && dragHelper.tab === tabButton
                readonly property bool moving: dragHelper.local && dragHelper.tab === tabButton
                z: moving ? 2 : tabButton.checked ? 1 : 0

                transform: Translate {
                    x: tabButton.moving ? dragHelper.tabX - tabButton.x + root.view.contentX : 0
                }

                // Carry the toolbar surface behind the moving tab's styled background.
                Rectangle {
                    anchors.fill: parent
                    z: -2
                    visible: tabButton.moving
                    color: root.barColor
                }

                DropArea {
                    id: contentDrop

                    anchors.fill: parent

                    onEntered: event => {
                        event.accepted = false;

                        if ((event.supportedActions & Qt.CopyAction) !== 0
                            && !event.formats.includes("application/x-kwi-terminal-tab")
                            && (event.hasText || event.hasUrls || event.formats.includes("application/vnd.portal.filetransfer"))) {
                            event.accept(Qt.CopyAction);
                        }
                    }

                    onDropped: event => event.accepted = false

                    Timer {
                        interval: 800 // Matches Dolphin.
                        running: contentDrop.containsDrag && contentDrop.enabled && !tabButton.checked

                        onTriggered: root.activated(tabButton.index)
                    }
                }

                onClicked: root.activated(index)
                onCloseRequested: root.sessions.closeSession(index)
                onContextRequested: root.contextRequested(session)
                onRenameRequested: root.renameRequested(index)
                onDragRequested: (hotSpot, scenePosition) => dragHelper.start(tabButton, session, hotSpot, scenePosition)
                onDragMoved: scenePosition => dragHelper.move(scenePosition)
                onDragReleased: accepted => dragHelper.release(tabButton, accepted)
                onNavigationRequested: key => tabBar.navigateKey(key)
            }
        }

        // custom-arch : la partie vide de la barre d'onglets déplace la fenêtre.
        // L'overlay laisse passer les clics qui tombent sur un onglet.
        MouseArea {
            id: headerDragArea
            parent: tabBar
            anchors.fill: parent
            z: 1000
            acceptedButtons: Qt.LeftButton

            property real lastReleaseTime: 0
            property bool moveStarted: false

            function onTab(point: point): bool {
                if (!root.view)
                    return false;

                const p = tabBar.mapToItem(root.view, point.x, point.y);
                const index = root.view.indexAt(p.x + root.view.contentX, p.y + root.view.contentY);
                if (index < 0)
                    return false;

                const item = root.view.itemAtIndex(index);
                if (!item)
                    return false;

                // La marge haute de l'onglet reste une zone d'en-tête.
                const local = item.mapFromItem(root.view, p.x, p.y);
                return local.y >= root.tabTopInset;
            }

            onPressed: mouse => {
                if (onTab(Qt.point(mouse.x, mouse.y))) {
                    mouse.accepted = false;
                    return;
                }
                const now = Date.now();
                if (lastReleaseTime > 0 && now - lastReleaseTime < 450) {
                    // Double-clic sur l'en-tête : bascule maximisé / restauré.
                    lastReleaseTime = 0;
                    moveTimer.stop();
                    root.windowToggleMaximizeRequested();
                    return;
                }
                moveStarted = false;
                moveTimer.restart();
            }
            onReleased: {
                moveTimer.stop();
                if (!moveStarted)
                    lastReleaseTime = Date.now();
                moveStarted = false;
            }
            onCanceled: {
                moveTimer.stop();
                moveStarted = false;
            }
            onDoubleClicked: mouse => {
                if (onTab(Qt.point(mouse.x, mouse.y)))
                    mouse.accepted = false;
            }

            Timer {
                id: moveTimer
                interval: 120
                repeat: false
                onTriggered: {
                    headerDragArea.moveStarted = true;
                    root.windowDragRequested();
                }
            }
        }

        MouseArea {
            parent: root.view
            anchors.fill: parent
            z: 1
            acceptedButtons: Qt.NoButton

            property point accumulatedAngleDelta

            onWheel: event => {
                accumulatedAngleDelta = Qt.point(accumulatedAngleDelta.x + event.angleDelta.x, accumulatedAngleDelta.y + event.angleDelta.y);
                const direction = accumulatedAngleDelta.x >= 120 || accumulatedAngleDelta.y >= 120 ? -1
                    : accumulatedAngleDelta.x <= -120 || accumulatedAngleDelta.y <= -120 ? 1 : 0;

                if (direction !== 0) {
                    accumulatedAngleDelta = Qt.point(0, 0);
                    const index = Math.max(0, Math.min(root.count - 1, root.currentIndex + direction));

                    if (index !== root.currentIndex)
                        root.activated(index);
                }
            }
        }

        MouseArea {
            parent: root.view
            width: Math.max(0, Math.min(root.view.width, root.occupiedLeft))
            height: root.view.height
            acceptedButtons: Qt.LeftButton

            onDoubleClicked: root.newTabRequested()
        }

        DropArea {
            id: tabDrop

            objectName: "terminalTabDropArea"

            // An explicit parent keeps this overlay out of the TabBar's content model.
            parent: root.view
            anchors.fill: parent
            z: 2
            keys: ["application/x-kwi-terminal-tab"]

            readonly property real pointerX: dragHelper.local ? dragHelper.pointerPosition.x : drag.x
            readonly property bool reordering: containsDrag || dragHelper.local
            readonly property int insertionIndex: insertionAt(pointerX)

            function insertionAt(position: real): int {
                for (let index = 0; index < root.count; ++index) {
                    const tab = tabBar.itemAt(index);
                    const midpoint = tab.x + tab.width / 2 - root.view.contentX;

                    if (tabBar.mirrored ? position > midpoint : position < midpoint)
                        return index;
                }

                return root.count;
            }

            readonly property real insertionX: {
                const tab = tabBar.itemAt(Math.min(insertionIndex, root.count - 1));

                if (!tab)
                    return 0;

                const trailing = insertionIndex === root.count;

                return tab.x - root.view.contentX + ((trailing !== tabBar.mirrored) ? tab.width : 0);
            }

            readonly property int scrollDirection: !reordering || !root.overflowing ? 0 : pointerX < Kirigami.Units.gridUnit ? -1 : pointerX > width - Kirigami.Units.gridUnit ? 1 : 0

            onEntered: event => {
                event.accepted = root.dragController !== null && root.dragController.acceptsTabDrag(event.getDataAsString("application/x-kwi-terminal-tab"));
            }

            onDropped: event => {
                event.accepted = false;

                if (root.dragController !== null && root.dragController.dropTab(event.getDataAsString("application/x-kwi-terminal-tab"), root.sessions, insertionAt(event.x)))
                    event.accept(Qt.MoveAction);
            }

            Rectangle {
                objectName: "terminalTabDropIndicator"
                visible: tabDrop.reordering
                x: Math.max(0, Math.min(tabDrop.width - width, tabDrop.insertionX - width / 2))
                y: Kirigami.Units.smallSpacing
                width: Kirigami.Units.smallSpacing / 2
                height: Math.max(0, parent.height - 2 * y)
                color: Kirigami.Theme.highlightColor
            }

            Timer {
                interval: 60
                repeat: true
                running: tabDrop.scrollDirection !== 0

                onTriggered: root.scrollTabs(tabDrop.scrollDirection * Kirigami.Units.gridUnit)
            }
        }

        MouseArea {
            parent: root.view
            x: Math.max(0, Math.min(root.view.width, root.occupiedRight))
            width: root.view.width - x
            height: root.view.height
            acceptedButtons: Qt.LeftButton

            onDoubleClicked: root.newTabRequested()
        }

        // custom-arch : boutons de défilement en surimpression (ne prennent pas
        // de place dans la barre, pour garder le même écart avec le « + »).
        ScrollButton {
            objectName: "previousTabsButton"
            parent: tabBar
            z: 2000
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            visible: root.overflowing
            enabled: !root.view.atXBeginning
            icon.name: "arrow-left"
            text: KI18n.i18nc("@action:button", "Scroll Tabs Left")

            onClicked: root.scrollTabs(-root.view.width / 2)

            Controls.ToolTip.text: text
            Controls.ToolTip.visible: hovered
            Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
        }

        ScrollButton {
            objectName: "nextTabsButton"
            parent: tabBar
            z: 2000
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: root.overflowing
            enabled: !root.view.atXEnd
            icon.name: "arrow-right"
            text: KI18n.i18nc("@action:button", "Scroll Tabs Right")

            onClicked: root.scrollTabs(root.view.width / 2)

            Controls.ToolTip.text: text
            Controls.ToolTip.visible: hovered
            Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
    }
}
