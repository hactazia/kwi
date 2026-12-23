// SPDX-FileCopyrightText: 2026 Eike Hein <hein@kde.org>
// SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL

pragma ComponentBehavior: Bound

import QtQuick
import QtQml.Models
import QtQuick.Window
import QtQuick.Controls as Controls
import QtQuick.Layouts
import QtQuick.Dialogs as Dialogs
import Qt.labs.platform as Platform
import org.kde.ki18n
import org.kde.notification as KNotification
import org.kde.kirigami as Kirigami
import org.kde.kirigami.dialogs as KirigamiDialogs
import org.kde.kirigami.actioncollection as AC
import org.kde.kirigami.delegates as KirigamiDelegates
import org.kde.kirigamiaddons.settings as Settings
import org.kde.kwi

Kirigami.ApplicationWindow {
    id: root

    required property AppSettings appSettings
    required property PresetCatalog terminalPresets
    required property PresetEditor presetEditor
    required property ColorSchemeModel terminalPalettes
    required property SessionModel sessionModel
    required property DesktopIntegration desktopIntegration

    objectName: "mainWindow"

    width: 1000
    height: 650
    minimumWidth: 480
    minimumHeight: 320
    visible: false

    // custom-arch : barre d'onglets = barre de titre (boutons de fenêtre intégrés).
    flags: Qt.Window | Qt.FramelessWindowHint

    // Keep the surface alpha-capable for runtime opacity changes.
    color: "transparent"

    background: Item {}

    // Kwi provides its own configurable Quit action.
    quitAction.enabled: false

    title: root.currentSession ? (root.appSettings.windowTitleFromApplication ? root.currentSession.applicationTitle : root.currentSession.title) : ""

    property WindowManager tabDragController: null
    property bool findVisible: false
    readonly property var terminal: terminalPane.terminal

    // Qt 6.11 Action shortcuts in unopened MenuItems can trigger through modal dialogs.
    // Remove when Qt blocks these shortcuts while a modal dialog is open.
    readonly property bool terminalActionsEnabled: !root.desktopIntegration.windowBlocked && !closeDialog.visible && !pasteDialog.visible && !renameDialog.visible && !chooserDialog.visible && !saveDialog.visible && !settingsView.configViewItem
    readonly property bool historyScrollActionsEnabled: root.terminalActionsEnabled && root.currentSession && root.terminal.activeFocus && !root.currentSession.alternateScreen && !root.terminal.keyboardSelectionMode
    readonly property bool tabBarVisible: !root.appSettings.autoHideTabBar || root.sessionModel.count > 1
    readonly property TerminalSession currentSession: root.sessionModel.currentSession
    // custom-arch : bande d'onglets couleur normale, distincte du fond du terminal
    readonly property color tabBarColor: {
        const c = Qt.lighter(Kirigami.Theme.backgroundColor, 1.35);
        return Qt.rgba(c.r, c.g, c.b, 1);
    }

    function launchPreset(name: string): void {
        if (root.sessionModel.newSessionWithPreset(name)) {
            root.focusTerminal();

        } else {
            root.showPassiveNotification(KI18n.i18nc("@info", "The terminal preset is no longer available."));
        }
    }

    // custom-arch : menus contextuels natifs (QMenu / style Breeze système)
    property TerminalSession contextTabSession: null
    property url contextLinkUrl

    function menuActionItem(action, overrides) {
        const item = {
            text: action.text,
            icon: action.icon ? action.icon.name : "",
            shortcut: action.shortcut,
            enabled: action.enabled,
            visible: action.visible,
            checkable: action.checkable,
            checked: action.checked,
            action: action
        };
        if (overrides) {
            for (const key in overrides)
                item[key] = overrides[key];
        }
        return item;
    }

    function plainMenuItem(id, action, overrides) {
        const item = {
            id: id,
            text: action.text,
            icon: action.icon ? action.icon.name : "",
            shortcut: action.shortcut,
            enabled: action.enabled,
            visible: action.visible,
            checkable: action.checkable,
            checked: action.checked
        };
        if (overrides) {
            for (const key in overrides)
                item[key] = overrides[key];
        }
        return item;
    }

    function presetMenuItems() {
        const items = [];
        const entries = root.terminalPresets.entries;
        for (let i = 0; i < entries.length; ++i) {
            const entry = entries[i];
            items.push({
                id: "preset:" + entry.name,
                text: entry.label,
                icon: "utilities-terminal",
                enabled: root.terminalActionsEnabled
            });
        }
        items.push({ separator: true });
        items.push({
            id: "presets:manage",
            text: KI18n.i18nc("@action:inmenu", "Manage Presets…"),
            icon: "configure",
            enabled: root.terminalActionsEnabled
        });
        return items;
    }

    function webShortcutMenuItems() {
        const items = [];
        for (let i = 0; i < webShortcuts.count; ++i) {
            const provider = webShortcuts.providerAt(i);
            items.push({ id: "web:" + i, text: provider.name, icon: provider.iconName });
        }
        if (webShortcuts.canConfigure) {
            items.push({ separator: true });
            items.push({
                id: "web:configure",
                text: KI18n.i18nc("@action:inmenu", "Configure Web Shortcuts…"),
                icon: "configure"
            });
        }
        return items;
    }

    function applicationMenuItems() {
        return [
            menuActionItem(newWindowAction),
            menuActionItem(newTabAction),
            { title: KI18n.i18nc("@title:menu", "New Tab with Preset"), items: presetMenuItems() },
            {
                title: KI18n.i18nc("@title:menu", "Tabs"),
                items: [
                    menuActionItem(renameTabAction),
                    menuActionItem(nextTabAction),
                    menuActionItem(previousTabAction),
                    menuActionItem(lastUsedTabAction),
                    menuActionItem(searchTabsAction),
                    { separator: true },
                    menuActionItem(moveTabLeftAction),
                    menuActionItem(moveTabRightAction),
                    menuActionItem(detachTabAction),
                    menuActionItem(closeTabAction)
                ]
            },
            {
                title: KI18n.i18nc("@title:menu", "Edit"),
                items: [
                    menuActionItem(copyAction),
                    menuActionItem(pasteAction),
                    menuActionItem(pasteSelectionAction),
                    menuActionItem(selectAllAction),
                    menuActionItem(selectionModeAction),
                    menuActionItem(readOnlyAction),
                    { separator: true },
                    menuActionItem(findAction),
                    menuActionItem(findNextAction),
                    menuActionItem(findPreviousAction)
                ]
            },
            {
                title: KI18n.i18nc("@title:menu", "Output"),
                items: [
                    menuActionItem(saveOutputAction),
                    menuActionItem(clearHistoryAction),
                    menuActionItem(resetTerminalAction),
                    { separator: true },
                    menuActionItem(previousPromptAction),
                    menuActionItem(nextPromptAction),
                    menuActionItem(copyCommandOutputAction),
                    menuActionItem(openDirectoryAction),
                    menuActionItem(openLinkChooserAction),
                    { separator: true },
                    menuActionItem(monitorActivityAction),
                    menuActionItem(monitorSilenceAction)
                ]
            },
            {
                title: KI18n.i18nc("@title:menu", "View"),
                items: [
                    menuActionItem(zoomInAction),
                    menuActionItem(zoomOutAction),
                    menuActionItem(resetZoomAction),
                    menuActionItem(fullscreenAction),
                    menuActionItem(autoHideTabBarAction)
                ]
            },
            { separator: true },
            menuActionItem(settingsAction),
            menuActionItem(notificationsAction),
            menuActionItem(aboutAction),
            menuActionItem(aboutKdeAction),
            { separator: true },
            menuActionItem(applicationQuitAction)
        ];
    }

    function tabContextMenuItems(session) {
        const index = session !== null ? root.sessionModel.indexOf(session) : -1;
        return [
            plainMenuItem("tab:rename", renameTabAction, { enabled: session !== null }),
            plainMenuItem("tab:moveLeft", moveTabLeftAction, { enabled: index > 0 }),
            plainMenuItem("tab:moveRight", moveTabRightAction, { enabled: index >= 0 && index < root.sessionModel.count - 1 }),
            plainMenuItem("tab:detach", detachTabAction, { enabled: session !== null && root.sessionModel.count > 1 }),
            { separator: true },
            plainMenuItem("tab:close", closeTabAction, { enabled: session !== null })
        ];
    }

    function terminalContextMenuItems() {
        const hasLink = root.contextLinkUrl.toString().length > 0;
        const items = [
            { id: "link:open", text: KI18n.i18nc("@action", "Open Link"), icon: "document-open", visible: hasLink },
            { id: "link:copy", text: KI18n.i18nc("@action", "Copy Link"), icon: "edit-copy", visible: hasLink },
            { separator: true, visible: hasLink },
            menuActionItem(copyAction),
            menuActionItem(copyCommandOutputAction),
            menuActionItem(pasteAction),
            menuActionItem(selectAllAction),
            { separator: true },
            menuActionItem(findAction)
        ];
        if (webShortcuts.count > 0) {
            items.push({
                title: webShortcuts.title,
                icon: "preferences-web-browser-shortcuts",
                items: webShortcutMenuItems()
            });
        }
        items.push({ separator: true });
        items.push(menuActionItem(openDirectoryAction));
        items.push({ separator: true, visible: !root.tabBarVisible });
        items.push(menuActionItem(settingsAction, { visible: !root.tabBarVisible }));
        return items;
    }

    function handleMenuAction(id) {
        if (id.indexOf("preset:") === 0) {
            root.launchPreset(id.substring(7));
        } else if (id === "presets:manage") {
            settingsView.open("presets");
        } else if (id === "tab:rename") {
            root.showRename(root.contextTabSession);
        } else if (id === "tab:moveLeft") {
            const index = root.sessionModel.indexOf(root.contextTabSession);
            root.sessionModel.moveSession(index, index - 1);
        } else if (id === "tab:moveRight") {
            const index = root.sessionModel.indexOf(root.contextTabSession);
            root.sessionModel.moveSession(index, index + 1);
        } else if (id === "tab:detach") {
            root.sessionModel.detachSession(root.sessionModel.indexOf(root.contextTabSession));
        } else if (id === "tab:close") {
            root.sessionModel.closeSession(root.sessionModel.indexOf(root.contextTabSession));
        } else if (id === "link:open") {
            root.desktopIntegration.openUrl(root.contextLinkUrl);
        } else if (id === "link:copy") {
            root.terminal.copyLink(root.contextLinkUrl);
        } else if (id === "web:configure") {
            webShortcuts.configure();
        } else if (id.indexOf("web:") === 0) {
            root.desktopIntegration.openUrl(webShortcuts.searchUrl(parseInt(id.substring(4))));
        }
    }

    SystemMenu {
        id: systemMenu

        onTriggered: id => root.handleMenuAction(id)
    }

    // custom-arch : boutons plats comme les tuiles de la barre des tâches.
    component FlatToolButton: Controls.ToolButton {
        id: flatButton

        Kirigami.MnemonicData.enabled: false
        display: Controls.AbstractButton.IconOnly
        icon.width: Kirigami.Units.iconSizes.small
        icon.height: Kirigami.Units.iconSizes.small
        // custom-arch : bouton carré, icône à 75 % de la taille du bouton.
        readonly property int buttonSize: Math.round(Kirigami.Units.gridUnit * 1.35)
        implicitWidth: buttonSize
        implicitHeight: buttonSize
        Layout.minimumWidth: buttonSize
        Layout.minimumHeight: buttonSize
        Layout.alignment: Qt.AlignVCenter

        // Le style Breeze dessine l'icône dans son fond : on remplace les deux.
        contentItem: Item {
            Kirigami.Icon {
                anchors.centerIn: parent
                source: flatButton.icon.name.length > 0 ? flatButton.icon.name : flatButton.icon.source
                color: Kirigami.Theme.textColor
                width: Math.round(flatButton.buttonSize * 0.75)
                height: width
            }
        }

        background: Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: 6
            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b,
                           flatButton.pressed ? 0.17 : flatButton.hovered || flatButton.down ? 0.10 : 0)
            border.width: 1
            border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b,
                                  flatButton.hovered || flatButton.down ? 0.07 : 0)
            Behavior on color { ColorAnimation { duration: 120 } }
        }
    }

    // custom-arch : pastilles colorées du décor Plasma (icône au survol)
    component PlasmaWindowButton: Controls.ToolButton {
        id: plasmaButton

        property color accent: "#8b8d98"
        property string glyph: "close"
        // custom-arch : couleur du symbole = fond de fenêtre système (blanc en
        // thème clair, noir en thème sombre) ; relue à chaque changement de thème
        readonly property color glyphColor: Kirigami.Theme.backgroundColor
        onGlyphColorChanged: glyphCanvas.requestPaint()

        Kirigami.MnemonicData.enabled: false
        display: Controls.AbstractButton.IconOnly
        readonly property int buttonSize: Math.round(Kirigami.Units.gridUnit * 1.35)
        implicitWidth: buttonSize
        implicitHeight: buttonSize
        Layout.minimumWidth: buttonSize
        Layout.minimumHeight: buttonSize
        Layout.alignment: Qt.AlignVCenter

        background: Rectangle {
            anchors.centerIn: parent
            width: Math.round(Kirigami.Units.gridUnit * 0.8)
            height: width
            radius: width / 2
            color: {
                const c = plasmaButton.accent;
                if (plasmaButton.pressed)
                    return Qt.hsla(c.hslHue, c.hslSaturation * 0.5, c.hslLightness * 0.92, 1);
                if (plasmaButton.hovered)
                    return Qt.hsla(c.hslHue, Math.min(1, c.hslSaturation * 1.35), c.hslLightness * 0.97, 1);
                return c;
            }
            Behavior on color { ColorAnimation { duration: 120 } }
        }

        contentItem: Item {
            Canvas {
                id: glyphCanvas

                anchors.centerIn: parent
                // custom-arch : petite icône au centre de la pastille (style Plasma)
                width: Math.round(plasmaButton.buttonSize * 0.25)
                height: width
                opacity: plasmaButton.hovered || plasmaButton.pressed ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 90 } }

                Connections {
                    target: plasmaButton
                    function onGlyphChanged() { glyphCanvas.requestPaint(); }
                }
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                const glyphColor = plasmaButton.glyphColor;
                ctx.strokeStyle = Qt.rgba(glyphColor.r, glyphColor.g, glyphColor.b, 1);
                ctx.lineWidth = Math.max(1.2, width * 0.15);
                ctx.lineCap = "round";
                ctx.lineJoin = "round";
                const m = width * 0.12;
                ctx.beginPath();
                switch (plasmaButton.glyph) {
                case "minimize": {
                    const y = Math.round(height * 0.5);
                    ctx.moveTo(m, y);
                    ctx.lineTo(width - m, y);
                    break;
                }
                case "maximize":
                    ctx.rect(m, m, width - 2 * m, height - 2 * m);
                    break;
                case "restore": {
                    const s = width * 0.55;
                    ctx.rect(m + width * 0.14, m, s, s);
                    ctx.rect(m, m + width * 0.14, s, s);
                    break;
                }
                default:
                    ctx.moveTo(m, m);
                    ctx.lineTo(width - m, height - m);
                    ctx.moveTo(width - m, m);
                    ctx.lineTo(m, height - m);
                }
                    ctx.stroke();
                }
            }
        }
    }

    function search(forward: bool): void {
        findBar.search(forward);
    }

    function showRename(session: TerminalSession): void {
        renameDialog.targetSession = session;
        renameField.text = session ? session.customTitle : "";
        renameDialog.open();
    }

    function showChooser(links: bool): void {
        chooserDialog.choosingLinks = links;
        chooserDialog.entries = links ? terminal.links() : root.sessionModel.entries();
        chooserDialog.open();
    }

    function chooseEntry(entry): void {
        chooserDialog.close();

        if (chooserDialog.choosingLinks) {
            root.desktopIntegration.openUrl(entry.url);
        } else {
            root.sessionModel.currentIndex = root.sessionModel.indexOf(entry.session);
        }
    }

    function initialWindowSize(): size {
        terminalToolBar.contentItem.ensurePolished();
        const terminalSize = terminalPane.sizeForGrid(root.appSettings.windowColumns, root.appSettings.windowRows);
        return Qt.size(terminalSize.width, terminalSize.height + (root.tabBarVisible ? terminalToolBar.implicitHeight : 0));
    }

    function focusTerminal(): void {
        terminal.forceActiveFocus();
    }

    function toggleMaximized(): void {
        if (root.visibility === Window.Maximized || root.visibility === Window.FullScreen) {
            root.showNormal();
        } else {
            root.showMaximized();
        }
    }

    function showFind(): void {
        findVisible = true;
        findBar.focusSearch();
    }

    function hideFind(): void {
        findVisible = false;
        findBar.cancelPendingSearch();
        terminal.clearSearch();
        focusTerminal();
    }

    function switchTab(offset: int): void {
        if (root.sessionModel.count > 0) {
            root.sessionModel.currentIndex = (root.sessionModel.currentIndex + offset + root.sessionModel.count) % root.sessionModel.count;
            root.focusTerminal();
        }
    }

    onClosing: event => {
        event.accepted = false;
        root.sessionModel.closeAll();
    }

    Connections {
        target: root.sessionModel

        function onRowsAboutToBeRemoved(parent: var, first: int, last: int): void {
            if (last - first + 1 === root.sessionModel.count) {
                // Hide before removing the terminal's content from the scene.
                root.hide();
            }
        }

        function onCurrentIndexChanged(): void {
            if (pasteDialog.visible && pasteDialog.targetSession !== root.sessionModel.currentSession) {
                pasteDialog.reject();
            }
        }

        function onCloseConfirmationRequested(requestId: double, scope: int, title: string): void {
            if (pasteDialog.visible) {
                pasteDialog.reject();
            }

            if (renameDialog.visible) {
                renameDialog.reject();
            }

            if (chooserDialog.visible) {
                chooserDialog.reject();
            }

            closeDialog.requestId = requestId;
            closeDialog.scope = scope;
            closeDialog.sessionTitle = title;
            closeDialog.open();
        }

        function onCloseConfirmationCancelled(requestId: double): void {
            if (closeDialog.requestId === requestId) {
                closeDialog.requestId = 0;
                closeDialog.close();
            }
        }
    }

    Kirigami.Action {
        id: newWindowAction

        objectName: "newWindowAction"
        AC.ActionCollection.collection: "org.kde.kwi.tabs"
        AC.ActionCollection.action: "new_window"
        enabled: root.terminalActionsEnabled

        onTriggered: root.sessionModel.newWindow()
    }

    Kirigami.Action {
        id: newTabAction

        objectName: "newTabAction"
        AC.ActionCollection.collection: "org.kde.kwi.tabs"
        AC.ActionCollection.action: "new_tab"
        enabled: root.terminalActionsEnabled

        onTriggered: {
            root.sessionModel.newSession();
            root.focusTerminal();
        }
    }

    Kirigami.Action {
        id: closeTabAction

        objectName: "closeTabAction"
        AC.ActionCollection.collection: "org.kde.kwi.tabs"
        AC.ActionCollection.action: "close_tab"
        enabled: root.terminalActionsEnabled && root.sessionModel.count > 0

        onTriggered: root.sessionModel.closeSession(root.sessionModel.currentIndex)
    }

    Kirigami.Action {
        id: renameTabAction

        objectName: "renameTabAction"
        AC.ActionCollection.collection: "org.kde.kwi.tabs"
        AC.ActionCollection.action: "rename_tab"
        enabled: root.terminalActionsEnabled && root.currentSession

        onTriggered: root.showRename(root.currentSession)
    }

    Kirigami.Action {
        id: nextTabAction

        objectName: "nextTabAction"
        AC.ActionCollection.collection: "org.kde.kwi.tabs"
        AC.ActionCollection.action: "next_tab"
        enabled: root.terminalActionsEnabled && root.sessionModel.count > 1

        onTriggered: root.switchTab(1)
    }

    Kirigami.Action {
        id: previousTabAction

        objectName: "previousTabAction"
        AC.ActionCollection.collection: "org.kde.kwi.tabs"
        AC.ActionCollection.action: "previous_tab"
        enabled: root.terminalActionsEnabled && root.sessionModel.count > 1

        onTriggered: root.switchTab(-1)
    }

    Kirigami.Action {
        id: lastUsedTabAction

        objectName: "lastUsedTabAction"
        AC.ActionCollection.collection: "org.kde.kwi.tabs"
        AC.ActionCollection.action: "last_used_tab"
        enabled: root.terminalActionsEnabled && root.sessionModel.count > 1

        onTriggered: {
            root.sessionModel.activateLastUsed();
            root.focusTerminal();
        }
    }

    Kirigami.Action {
        id: lastUsedTabReverseAction

        objectName: "lastUsedTabReverseAction"
        AC.ActionCollection.collection: "org.kde.kwi.tabs"
        AC.ActionCollection.action: "last_used_tab_reverse"
        enabled: root.terminalActionsEnabled && root.sessionModel.count > 1

        onTriggered: {
            root.sessionModel.activateLastUsed(true);
            root.focusTerminal();
        }
    }

    Kirigami.Action {
        id: moveTabLeftAction

        objectName: "moveTabLeftAction"
        AC.ActionCollection.collection: "org.kde.kwi.tabs"
        AC.ActionCollection.action: "move_tab_left"
        enabled: root.terminalActionsEnabled && root.sessionModel.currentIndex > 0

        onTriggered: root.sessionModel.moveSession(root.sessionModel.currentIndex, root.sessionModel.currentIndex - 1)
    }

    Kirigami.Action {
        id: moveTabRightAction

        objectName: "moveTabRightAction"
        AC.ActionCollection.collection: "org.kde.kwi.tabs"
        AC.ActionCollection.action: "move_tab_right"
        enabled: root.terminalActionsEnabled && root.sessionModel.currentIndex < root.sessionModel.count - 1

        onTriggered: root.sessionModel.moveSession(root.sessionModel.currentIndex, root.sessionModel.currentIndex + 1)
    }

    Kirigami.Action {
        id: detachTabAction

        objectName: "detachTabAction"
        AC.ActionCollection.collection: "org.kde.kwi.tabs"
        AC.ActionCollection.action: "detach_tab"
        enabled: root.terminalActionsEnabled && root.sessionModel.count > 1

        onTriggered: root.sessionModel.detachSession(root.sessionModel.currentIndex)
    }

    Kirigami.Action {
        id: searchTabsAction

        objectName: "searchTabsAction"
        AC.ActionCollection.collection: "org.kde.kwi.tabs"
        AC.ActionCollection.action: "search_tabs"
        enabled: root.terminalActionsEnabled

        onTriggered: root.showChooser(false)
    }

    Kirigami.Action {
        id: copyAction

        objectName: "copyAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "copy"
        enabled: root.terminalActionsEnabled && root.terminal.hasSelection

        onTriggered: root.terminal.copy()
    }

    Kirigami.Action {
        id: pasteAction

        objectName: "pasteAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "paste"
        enabled: root.terminalActionsEnabled && root.currentSession && root.currentSession.active && !root.currentSession.readOnly

        onTriggered: root.terminal.paste()
    }

    Kirigami.Action {
        id: pasteSelectionAction

        objectName: "pasteSelectionAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "paste_selection"
        enabled: root.terminalActionsEnabled && root.currentSession && root.currentSession.active && !root.currentSession.readOnly

        onTriggered: root.terminal.pasteSelection()
    }

    Kirigami.Action {
        id: selectAllAction

        objectName: "selectAllAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "select_all"
        enabled: root.terminalActionsEnabled

        onTriggered: root.terminal.selectAll()
    }

    Kirigami.Action {
        id: selectionModeAction

        objectName: "selectionModeAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "selection_mode"
        enabled: root.terminalActionsEnabled
        checkable: true
        checked: root.terminal.keyboardSelectionMode

        onTriggered: {
            root.terminal.toggleSelectionMode();
            root.focusTerminal();
        }
    }

    Kirigami.Action {
        id: saveOutputAction

        objectName: "saveOutputAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "save_output"
        enabled: root.terminalActionsEnabled && root.currentSession

        onTriggered: {
            saveDialog.targetSession = root.currentSession;
            saveDialog.open();
        }
    }

    Kirigami.Action {
        id: clearHistoryAction

        objectName: "clearHistoryAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "clear_history"
        enabled: root.terminalActionsEnabled && root.currentSession

        onTriggered: root.currentSession.clearScrollback()
    }

    Kirigami.Action {
        id: resetTerminalAction

        objectName: "resetTerminalAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "reset_terminal"
        enabled: root.terminalActionsEnabled && root.currentSession

        onTriggered: root.currentSession.resetTerminal()
    }

    Kirigami.Action {
        id: findAction

        objectName: "findAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "find"
        enabled: root.terminalActionsEnabled

        onTriggered: root.showFind()
    }

    Kirigami.Action {
        id: findNextAction

        objectName: "findNextAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "edit_find_next"
        enabled: root.terminalActionsEnabled && root.findVisible && findBar.text.length > 0

        onTriggered: root.search(true)
    }

    Kirigami.Action {
        id: findPreviousAction

        objectName: "findPreviousAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "edit_find_prev"
        enabled: root.terminalActionsEnabled && root.findVisible && findBar.text.length > 0

        onTriggered: root.search(false)
    }

    Kirigami.Action {
        id: scrollLineUpAction

        objectName: "scrollLineUpAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "scroll_line_up"
        enabled: root.historyScrollActionsEnabled

        onTriggered: root.terminal.scrollLines(-1)
    }

    Kirigami.Action {
        id: scrollLineDownAction

        objectName: "scrollLineDownAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "scroll_line_down"
        enabled: root.historyScrollActionsEnabled

        onTriggered: root.terminal.scrollLines(1)
    }

    Kirigami.Action {
        id: scrollPageUpAction

        objectName: "scrollPageUpAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "scroll_page_up"
        enabled: root.historyScrollActionsEnabled

        onTriggered: root.terminal.scrollPages(-1)
    }

    Kirigami.Action {
        id: scrollPageDownAction

        objectName: "scrollPageDownAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "scroll_page_down"
        enabled: root.historyScrollActionsEnabled

        onTriggered: root.terminal.scrollPages(1)
    }

    Kirigami.Action {
        id: previousPromptAction

        objectName: "previousPromptAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "previous_prompt"
        enabled: root.terminalActionsEnabled && root.currentSession

        onTriggered: root.currentSession.scrollPrompt(-1)
    }

    Kirigami.Action {
        id: nextPromptAction

        objectName: "nextPromptAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "next_prompt"
        enabled: root.terminalActionsEnabled && root.currentSession

        onTriggered: root.currentSession.scrollPrompt(1)
    }

    Kirigami.Action {
        id: copyCommandOutputAction

        objectName: "copyCommandOutputAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "copy_command_output"
        enabled: root.terminalActionsEnabled && root.currentSession

        onTriggered: {
            if (!root.terminal.copyCommandOutput())
                root.showPassiveNotification(KI18n.i18nc("@info", "No command output is marked by the shell in retained history."));
        }
    }

    Kirigami.Action {
        id: openDirectoryAction

        objectName: "openDirectoryAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "open_directory"
        enabled: root.terminalActionsEnabled && root.currentSession

        onTriggered: root.desktopIntegration.openCurrentDirectory(root.currentSession)
    }

    Kirigami.Action {
        id: openLinkChooserAction

        objectName: "openLinkChooserAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "open_link_chooser"
        enabled: root.terminalActionsEnabled

        onTriggered: root.showChooser(true)
    }

    Kirigami.Action {
        id: readOnlyAction

        objectName: "readOnlyAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "read_only"
        enabled: root.terminalActionsEnabled && root.currentSession
        checkable: true
        checked: root.currentSession ? root.currentSession.readOnly : false

        onTriggered: root.currentSession.readOnly = !root.currentSession.readOnly
    }

    Kirigami.Action {
        id: monitorActivityAction

        objectName: "monitorActivityAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "monitor_activity"
        enabled: root.terminalActionsEnabled && root.currentSession && root.currentSession.active
        checkable: true
        checked: root.currentSession ? root.currentSession.monitorActivity : false

        onTriggered: root.currentSession.monitorActivity = !root.currentSession.monitorActivity
    }

    Kirigami.Action {
        id: monitorSilenceAction

        objectName: "monitorSilenceAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "monitor_silence"
        enabled: root.terminalActionsEnabled && root.currentSession && root.currentSession.active
        checkable: true
        checked: root.currentSession ? root.currentSession.monitorSilence : false

        onTriggered: root.currentSession.monitorSilence = !root.currentSession.monitorSilence
    }

    Kirigami.Action {
        id: fullscreenAction

        objectName: "fullscreenAction"
        AC.ActionCollection.collection: "org.kde.kwi.tabs"
        AC.ActionCollection.action: "fullscreen"
        enabled: root.terminalActionsEnabled
        checkable: true
        checked: root.visibility === Window.FullScreen

        onTriggered: root.desktopIntegration.toggleFullScreen()
    }

    Kirigami.Action {
        id: zoomInAction

        objectName: "zoomInAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "view_zoom_in"
        enabled: root.terminalActionsEnabled

        onTriggered: root.terminal.zoomIn()
    }

    Kirigami.Action {
        id: zoomOutAction

        objectName: "zoomOutAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "view_zoom_out"
        enabled: root.terminalActionsEnabled

        onTriggered: root.terminal.zoomOut()
    }

    Kirigami.Action {
        id: resetZoomAction

        objectName: "resetZoomAction"
        AC.ActionCollection.collection: "org.kde.kwi.terminal"
        AC.ActionCollection.action: "reset_zoom"
        enabled: root.terminalActionsEnabled

        onTriggered: root.terminal.resetZoom()
    }

    Kirigami.Action {
        id: autoHideTabBarAction

        objectName: "autoHideTabBarAction"
        AC.ActionCollection.collection: "org.kde.kwi.tabs"
        AC.ActionCollection.action: "auto_hide_tab_bar"
        enabled: root.terminalActionsEnabled && !root.appSettings.isAutoHideTabBarImmutable
        checkable: true
        checked: root.appSettings.autoHideTabBar

        onTriggered: {
            root.appSettings.autoHideTabBar = checked;
            root.appSettings.save();
            root.focusTerminal();
        }
    }

    Kirigami.Action {
        id: settingsAction

        objectName: "settingsAction"
        AC.ActionCollection.collection: "org.kde.globalactions"
        AC.ActionCollection.action: AC.StandardActionData.Preferences
        enabled: root.terminalActionsEnabled

        onTriggered: settingsView.open()
    }

    Kirigami.Action {
        id: notificationsAction

        objectName: "notificationsAction"
        AC.ActionCollection.collection: "org.kde.globalactions"
        AC.ActionCollection.action: "options_configure_notifications"
        // Remove these suppressions when KNotifications adds qmltypes for this singleton.
        enabled: root.terminalActionsEnabled && KNotification.NotificationConfiguration.isAvailable // qmllint disable unresolved-type missing-property

        onTriggered: KNotification.NotificationConfiguration.show() // qmllint disable unresolved-type missing-property
    }

    Kirigami.Action {
        id: menuAction

        objectName: "menuAction"
        AC.ActionCollection.collection: "org.kde.globalactions"
        AC.ActionCollection.action: "menu"
        enabled: root.terminalActionsEnabled

        onTriggered: systemMenu.popup(root.applicationMenuItems())
    }

    Kirigami.Action {
        id: applicationQuitAction

        objectName: "quitAction"
        AC.ActionCollection.collection: "org.kde.globalactions"
        AC.ActionCollection.action: "quit"
        enabled: root.terminalActionsEnabled

        onTriggered: root.sessionModel.closeApplication()
    }

    Kirigami.Action {
        objectName: "findActionAction"
        AC.ActionCollection.collection: "org.kde.globalactions"
        AC.ActionCollection.action: "FindAction"
        enabled: root.terminalActionsEnabled
    }

    Kirigami.Action {
        objectName: "configureShortcutsAction"
        AC.ActionCollection.collection: "org.kde.globalactions"
        AC.ActionCollection.action: AC.StandardActionData.KeyBindings
        enabled: root.terminalActionsEnabled
    }

    Kirigami.Action {
        objectName: "reportBugAction"
        AC.ActionCollection.collection: "org.kde.globalactions"
        AC.ActionCollection.action: AC.StandardActionData.ReportBug
        enabled: root.terminalActionsEnabled
    }

    Kirigami.Action {
        objectName: "donateAction"
        AC.ActionCollection.collection: "org.kde.globalactions"
        AC.ActionCollection.action: AC.StandardActionData.Donate
        enabled: root.terminalActionsEnabled
    }

    Kirigami.Action {
        id: aboutAction

        objectName: "aboutAction"
        AC.ActionCollection.collection: "org.kde.globalactions"
        AC.ActionCollection.action: AC.StandardActionData.AboutApp
    }

    Kirigami.Action {
        id: aboutKdeAction

        objectName: "aboutKdeAction"
        AC.ActionCollection.collection: "org.kde.globalactions"
        AC.ActionCollection.action: AC.StandardActionData.AboutKDE
    }

    Kirigami.Action {
        id: menuSeparator

        separator: true
    }

    Loader {
        active: Kirigami.Settings.hasPlatformMenuBar

        sourceComponent: Platform.MenuBar {
            window: root

            Platform.Menu {
                title: KI18n.i18nc("@title:menu", "File")

                NativeMenuItem { action: newWindowAction }
                NativeMenuItem { action: newTabAction }

                Platform.Menu {
                    id: nativePresetsMenu

                    title: KI18n.i18nc("@title:menu", "New Tab with Preset")

                    Instantiator {
                        model: root.terminalPresets.entries

                        delegate: Platform.MenuItem {
                            required property var modelData

                            text: modelData.label
                            icon.name: "utilities-terminal"
                            enabled: root.terminalActionsEnabled

                            onTriggered: root.launchPreset(modelData.name)
                        }

                        onObjectAdded: (index, object) => nativePresetsMenu.insertItem(index, object)
                        onObjectRemoved: (index, object) => nativePresetsMenu.removeItem(object)
                    }

                    Platform.MenuSeparator {}

                    Platform.MenuItem {
                        text: KI18n.i18nc("@action:inmenu", "Manage Presets…")
                        icon.name: "configure"
                        enabled: root.terminalActionsEnabled

                        onTriggered: settingsView.open("presets")
                    }
                }

                Platform.MenuSeparator {}
                NativeMenuItem { action: closeTabAction }
                NativeMenuItem { action: applicationQuitAction; role: Platform.MenuItem.QuitRole }
            }

            NativeMenu {
                title: KI18n.i18nc("@title:menu", "Edit")
                actions: [copyAction, pasteAction, pasteSelectionAction, selectAllAction, selectionModeAction, readOnlyAction, menuSeparator, findAction, findNextAction, findPreviousAction]
            }

            Platform.Menu {
                title: KI18n.i18nc("@title:menu", "View")

                NativeMenu {
                    title: KI18n.i18nc("@title:menu", "Tabs")
                    actions: [renameTabAction, nextTabAction, previousTabAction, lastUsedTabAction, searchTabsAction, menuSeparator, moveTabLeftAction, moveTabRightAction, detachTabAction, closeTabAction]
                }

                NativeMenu {
                    title: KI18n.i18nc("@title:menu", "Output")
                    actions: [saveOutputAction, clearHistoryAction, resetTerminalAction, menuSeparator, previousPromptAction, nextPromptAction, copyCommandOutputAction, openDirectoryAction, openLinkChooserAction, menuSeparator, monitorActivityAction, monitorSilenceAction]
                }

                Platform.MenuSeparator {}
                NativeMenuItem { action: zoomInAction }
                NativeMenuItem { action: zoomOutAction }
                NativeMenuItem { action: resetZoomAction }
                NativeMenuItem { action: fullscreenAction }
                NativeMenuItem { action: autoHideTabBarAction }
            }

            Platform.Menu {
                title: KI18n.i18nc("@title:menu", "Settings")

                NativeMenuItem { action: settingsAction; role: Platform.MenuItem.PreferencesRole }
                NativeMenuItem { action: notificationsAction }
            }

            Platform.Menu {
                title: KI18n.i18nc("@title:menu", "Help")

                NativeMenuItem { action: aboutAction; role: Platform.MenuItem.AboutRole }
                NativeMenuItem { action: aboutKdeAction }
            }
        }
    }

    Connections {
        target: root.desktopIntegration

        function onWindowBlockedChanged(): void {
            if (root.terminalActionsEnabled) {
                root.focusTerminal();
            }
        }
    }

    Instantiator {
        model: 9

        delegate: Kirigami.Action {
            required property int index

            AC.ActionCollection.collection: "org.kde.kwi.tabs"
            AC.ActionCollection.action: "tab_" + (index + 1)
            enabled: root.terminalActionsEnabled && root.sessionModel.count > 1 && index < root.sessionModel.count

            onTriggered: {
                root.sessionModel.currentIndex = index;
                root.focusTerminal();
            }
        }
    }

    Settings.ConfigurationView {
        id: settingsView

        objectName: "settingsView"
        window: root
        modules: [
            Settings.ConfigurationModule {
                moduleId: "appearance"
                text: KI18n.i18nc("@title", "Appearance")
                icon.name: "preferences-desktop-theme-global"
                page: () => Qt.createComponent("org.kde.kwi", "AppearanceSettings")
                initialProperties: () => ({ appSettings: root.appSettings, terminalPalettes: root.terminalPalettes, autoHideTabBarAction: autoHideTabBarAction })
            },

            Settings.ConfigurationModule {
                moduleId: "behavior"
                text: KI18n.i18nc("@title", "Behavior")
                icon.name: "preferences-system"
                page: () => Qt.createComponent("org.kde.kwi", "BehaviorSettings")
                initialProperties: () => ({ appSettings: root.appSettings })
            },

            Settings.ConfigurationModule {
                moduleId: "terminal"
                text: KI18n.i18nc("@title", "Terminal")
                icon.name: "utilities-terminal"
                page: () => Qt.createComponent("org.kde.kwi", "TerminalSettings")
                initialProperties: () => ({ appSettings: root.appSettings })
            },

            Settings.ConfigurationModule {
                moduleId: "presets"
                text: KI18n.i18nc("@title", "Presets")
                icon.name: "view-list-details"
                page: () => Qt.createComponent("org.kde.kwi", "PresetsSettings")
                initialProperties: () => ({ appSettings: root.appSettings, terminalPresets: root.terminalPresets, editor: root.presetEditor })
            },

            Settings.ConfigurationModule {
                moduleId: "keyboard"
                text: KI18n.i18nc("@title", "Keyboard")
                icon.name: "input-keyboard"
                page: () => Qt.createComponent("org.kde.kwi", "KeyboardSettings")
            }
        ]
    }

    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.None
    pageStack.layers.Accessible.ignored: true

    pageStack.initialPage: Kirigami.Page {
        id: terminalPage

        padding: 0
        Accessible.ignored: true

        // Append tab drops not handled by a child drop area.
        background: DropArea {
            objectName: "terminalWindowDropArea"
            enabled: root.terminalActionsEnabled && root.tabDragController !== null
            keys: ["application/x-kwi-terminal-tab"]

            onEntered: event => {
                event.accepted = root.tabDragController !== null
                    && root.tabDragController.acceptsTabDrag(event.getDataAsString("application/x-kwi-terminal-tab"))
                    && root.sessionModel.indexOf(root.tabDragController.draggedSession) < 0;
            }

            onDropped: event => {
                event.accepted = false;

                if (root.tabDragController !== null && root.tabDragController.dropTab(event.getDataAsString("application/x-kwi-terminal-tab"), root.sessionModel, root.sessionModel.count))
                    event.accept(Qt.MoveAction);
            }
        }

        title: KI18n.i18nc("@title", "Terminal")

        Item {
            anchors.fill: parent

            Controls.ToolBar {
                id: terminalToolBar

                objectName: "terminalToolBar"
                visible: root.tabBarVisible
                anchors.left: parent.left
                anchors.right: parent.right
                y: root.appSettings.tabBarPosition === AppSettings.Bottom ? Math.round((parent.height - height) * tabFrame.dpr) / tabFrame.dpr : 0
                position: root.appSettings.tabBarPosition === AppSettings.Bottom ? Controls.ToolBar.Footer : Controls.ToolBar.Header
                leftPadding: Kirigami.Units.smallSpacing / 2
                rightPadding: Kirigami.Units.smallSpacing / 2
                topPadding: position === Controls.ToolBar.Footer ? sessionTabs.outerPadding : 0
                bottomPadding: position === Controls.ToolBar.Header ? sessionTabs.outerPadding : 0
                Kirigami.Theme.colorSet: position === Controls.ToolBar.Header ? Kirigami.Theme.Header : Kirigami.Theme.Window
                Kirigami.Theme.inherit: false

                // custom-arch : bande d'onglets couleur normale avec une découpe
                // à l'emplacement de l'onglet actif, pour que son fond soit
                // exactement le même que le terminal (même flou, même opacité).
                background: Canvas {
                    id: tabBarSurface

                    Connections {
                        target: sessionTabs
                        function onSelectedTabLeftChanged() { tabBarSurface.requestPaint(); }
                        function onSelectedTabRightChanged() { tabBarSurface.requestPaint(); }
                        function onXChanged() { tabBarSurface.requestPaint(); }
                        function onHeightChanged() { tabBarSurface.requestPaint(); }
                    }
                    Connections {
                        target: root
                        function onTabBarColorChanged() { tabBarSurface.requestPaint(); }
                    }
                    Connections {
                        target: terminalToolBar.contentItem
                        function onXChanged() { tabBarSurface.requestPaint(); }
                    }

                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        ctx.fillStyle = root.tabBarColor;
                        ctx.fillRect(0, 0, width, height);

                        if (!sessionTabs.visible || sessionTabs.selectedTabRight <= sessionTabs.selectedTabLeft)
                            return;

                        const sideInset = sessionTabs.activeTabSideInset;
                        const left = terminalToolBar.contentItem.x + sessionTabs.x + sessionTabs.selectedTabLeft + sideInset;
                        const right = terminalToolBar.contentItem.x + sessionTabs.x + sessionTabs.selectedTabRight - sideInset;
                        if (right <= left)
                            return;
                        const top = sessionTabs.y;
                        const bottom = top + sessionTabs.height;
                        const footer = root.appSettings.tabBarPosition === AppSettings.Bottom;

                        ctx.save();
                        if (footer) {
                            ctx.translate(0, top + bottom);
                            ctx.scale(1, -1);
                        }
                        ctx.globalCompositeOperation = "destination-out";
                        ctx.beginPath();
                        // custom-arch : même forme que l'onglet actif (coins hauts
                        // arrondis, retrait latéral, marge en haut).
                        const cutTop = top + sessionTabs.tabTopInset;
                        const r = Math.min(7, (right - left) / 2);
                        ctx.moveTo(left, bottom);
                        ctx.lineTo(left, cutTop + r);
                        ctx.quadraticCurveTo(left, cutTop, left + r, cutTop);
                        ctx.lineTo(right - r, cutTop);
                        ctx.quadraticCurveTo(right, cutTop, right, cutTop + r);
                        ctx.lineTo(right, bottom);
                        ctx.closePath();
                        ctx.fillStyle = "#000000";
                        ctx.fill();
                        ctx.restore();
                    }

                    // Fenêtre sans décoration KWin : glisser la barre déplace la fenêtre
                    MouseArea {
                        id: toolbarBackgroundDragArea
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton

                        property real lastReleaseTime: 0
                        property bool moveStarted: false

                        onPressed: {
                            const now = Date.now();
                            if (lastReleaseTime > 0 && now - lastReleaseTime < 450) {
                                lastReleaseTime = 0;
                                moveTimer.stop();
                                root.toggleMaximized();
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

                        Timer {
                            id: moveTimer
                            interval: 120
                            repeat: false
                            onTriggered: {
                                toolbarBackgroundDragArea.moveStarted = true;
                                root.startSystemMove();
                            }
                        }
                    }
                }

                Item {
                    id: tabFrame
                    visible: false

                    objectName: "terminalTabFrame"
                    parent: terminalToolBar
                    anchors.left: parent.left
                    anchors.right: parent.right
                    y: terminalToolBar.position === Controls.ToolBar.Footer ? 0 : terminalToolBar.height - height
                    height: Math.max(1, Math.floor(dpr)) / dpr
                    Kirigami.Theme.colorSet: Kirigami.Theme.Window
                    Kirigami.Theme.inherit: false
                    z: 1

                    readonly property real dpr: typeof root.devicePixelRatio === "number" ? root.devicePixelRatio : Screen.devicePixelRatio
                    readonly property real tabOrigin: terminalToolBar.contentItem.x + sessionTabs.x
                    readonly property real gapStart: Math.max(0, Math.min(width, Math.round((tabOrigin + sessionTabs.selectedTabLeft) * dpr) / dpr))
                    readonly property real gapEnd: Math.max(gapStart, Math.min(width, Math.round((tabOrigin + sessionTabs.selectedTabRight) * dpr) / dpr))

                    Kirigami.Separator {
                        width: tabFrame.gapStart
                        height: tabFrame.height
                    }

                    Kirigami.Separator {
                        x: tabFrame.gapEnd
                        width: tabFrame.width - x
                        height: tabFrame.height
                    }
                }

                contentItem: RowLayout {
                    objectName: "terminalToolBarContents"
                    // custom-arch : même écart que celui entre les onglets
                    spacing: Kirigami.Units.smallSpacing

                    TerminalTabs {
                        id: sessionTabs

                        // custom-arch : largeur ajustée au contenu, pour placer le
                        // bouton « + » juste après le dernier onglet ; en cas de
                        // débordement la largeur est bornée à la place disponible
                        // (le reste est absorbé par l'espace vide à droite).
                        Layout.fillWidth: false
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: Math.min(sessionTabs.naturalWidth,
                            Math.max(sessionTabs.tabMinWidth,
                                terminalToolBar.width
                                - terminalToolBar.leftPadding
                                - terminalToolBar.rightPadding
                                - Math.round(Kirigami.Units.gridUnit * 1.35)
                                    * (2 + (windowButtons.visible ? 3 : 0) + (presetMenuButton.visible ? 1 : 0))
                                - (presetMenuButton.visible ? 5 : 4) * Kirigami.Units.smallSpacing
                                - Kirigami.Units.smallSpacing))
                        Layout.fillHeight: true
                        enabled: root.terminalActionsEnabled
                        sessions: root.sessionModel
                        dragController: root.tabDragController
                        position: root.appSettings.tabBarPosition === AppSettings.Bottom ? Controls.TabBar.Footer : Controls.TabBar.Header
                        outerPadding: 0
                        barColor: root.tabBarColor
                        terminalColor: root.terminal ? root.terminal.backgroundColor : Kirigami.Theme.backgroundColor
                        terminalForeground: root.terminal ? root.terminal.foregroundColor : Kirigami.Theme.textColor
                        terminalOpacity: root.appSettings.backgroundOpacity
                        showStatusIcons: root.appSettings.showTabStatusIcons

                        onWindowDragRequested: root.startSystemMove()
                        onWindowToggleMaximizeRequested: root.toggleMaximized()
                        onNewTabRequested: newTabAction.trigger()
                        onActivated: index => {
                            root.sessionModel.currentIndex = index;
                            root.focusTerminal();
                        }

                        onContextRequested: session => {
                            root.contextTabSession = session;
                            systemMenu.popup(root.tabContextMenuItems(session));
                        }

                        onRenameRequested: index => {
                            root.sessionModel.currentIndex = index;
                            root.showRename(root.currentSession);
                        }
                    }

                    // custom-arch : bouton « + » placé après le dernier onglet
                    FlatToolButton {
                        action: newTabAction
                        objectName: "newTabButton"
                        // custom-arch : même écart visuel que celui entre deux onglets
                        Layout.leftMargin: -Kirigami.Units.smallSpacing / 2

                        // Terminal Alt keys are reserved for explicitly configured shortcuts.
                        Kirigami.MnemonicData.enabled: false
                        display: Controls.AbstractButton.IconOnly
                        icon.width: Kirigami.Units.iconSizes.small
                        icon.height: Kirigami.Units.iconSizes.small
                        Controls.ToolTip.text: newTabAction.text + (newTabAction.shortcut ? " (" + newTabAction.shortcut + ")" : "")
                        Controls.ToolTip.visible: hovered
                        Controls.ToolTip.delay: Kirigami.Units.toolTipDelay

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: systemMenu.popup(root.presetMenuItems())
                        }
                    }

                    FlatToolButton {
                        id: presetMenuButton

                        objectName: "newTabPresetButton"
                        focusPolicy: Qt.TabFocus
                        visible: root.terminalPresets.names.length > 1
                        enabled: root.terminalActionsEnabled
                        text: KI18n.i18nc("@action:button", "New Tab with Preset")
                        icon.name: "arrow-down"
                        icon.width: Kirigami.Units.iconSizes.small
                        icon.height: Kirigami.Units.iconSizes.small
                        display: Controls.AbstractButton.IconOnly
                        Kirigami.MnemonicData.enabled: false

                        down: pressed || systemMenu.open
                        onClicked: systemMenu.popup(root.presetMenuItems())

                        Controls.ToolTip.text: text
                        Controls.ToolTip.visible: (hovered || activeFocus) && !systemMenu.open
                        Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
                    }

                    // custom-arch : espace libre de l'en-tête : glisser déplace la
                    // fenêtre, double-clic bascule maximisé / restauré.
                    MouseArea {
                        id: headerSpacerDragArea

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        acceptedButtons: Qt.LeftButton

                        property real lastReleaseTime: 0
                        property bool moveStarted: false

                        onPressed: {
                            const now = Date.now();
                            if (lastReleaseTime > 0 && now - lastReleaseTime < 450) {
                                lastReleaseTime = 0;
                                spacerMoveTimer.stop();
                                root.toggleMaximized();
                                return;
                            }
                            moveStarted = false;
                            spacerMoveTimer.restart();
                        }
                        onReleased: {
                            spacerMoveTimer.stop();
                            if (!moveStarted)
                                lastReleaseTime = Date.now();
                            moveStarted = false;
                        }
                        onCanceled: {
                            spacerMoveTimer.stop();
                            moveStarted = false;
                        }

                        Timer {
                            id: spacerMoveTimer
                            interval: 120
                            repeat: false
                            onTriggered: {
                                headerSpacerDragArea.moveStarted = true;
                                root.startSystemMove();
                            }
                        }
                    }

                    FlatToolButton {
                        id: menuButton

                        objectName: "applicationMenuButton"
                        // custom-arch : au moins 2× l'écart entre onglets avec les boutons fenêtre
                        Layout.rightMargin: Kirigami.Units.smallSpacing
                        focusPolicy: Qt.TabFocus
                        Kirigami.MnemonicData.enabled: false
                        icon.name: "application-menu"
                        text: KI18n.i18nc("@action:button", "Application Menu")
                        display: Controls.AbstractButton.IconOnly
                        icon.width: Kirigami.Units.iconSizes.small
                        icon.height: Kirigami.Units.iconSizes.small

                        down: pressed || systemMenu.open
                        onClicked: systemMenu.popup(root.applicationMenuItems())

                        Controls.ToolTip.text: menuAction.text + (menuAction.shortcut ? " (" + menuAction.shortcut + ")" : "")
                        Controls.ToolTip.visible: (hovered || activeFocus) && !systemMenu.open
                        Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
                    }

                    // custom-arch : boutons de fenêtre sur la même ligne que les onglets
                    RowLayout {
                        id: windowButtons
                        spacing: 0
                        visible: root.visibility !== Window.FullScreen
                        Layout.alignment: Qt.AlignVCenter
                        Layout.minimumWidth: implicitWidth
                        Layout.minimumHeight: implicitHeight

                        PlasmaWindowButton {
                            objectName: "minimizeWindowButton"
                            glyph: "minimize"
                            accent: "#f5a623"
                            text: KI18n.i18nc("@action:button", "Minimize")
                            Controls.ToolTip.text: text
                            Controls.ToolTip.visible: hovered
                            Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
                            onClicked: root.showMinimized()
                        }

                        PlasmaWindowButton {
                            objectName: "maximizeWindowButton"
                            glyph: root.visibility === Window.Maximized || root.visibility === Window.FullScreen ? "restore" : "maximize"
                            accent: "#30a46c"
                            text: root.visibility === Window.Maximized || root.visibility === Window.FullScreen ? KI18n.i18nc("@action:button", "Restore") : KI18n.i18nc("@action:button", "Maximize")
                            Controls.ToolTip.text: text
                            Controls.ToolTip.visible: hovered
                            Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
                            onClicked: root.toggleMaximized()
                        }

                        PlasmaWindowButton {
                            objectName: "closeWindowButton"
                            glyph: "close"
                            accent: "#e5484d"
                            text: KI18n.i18nc("@action:button", "Close")
                            Controls.ToolTip.text: text
                            Controls.ToolTip.visible: hovered
                            Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
                            onClicked: root.close()
                        }
                    }
                }
            }

            ColumnLayout {
                id: terminalMessages

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: root.tabBarVisible && root.appSettings.tabBarPosition === AppSettings.Top ? terminalToolBar.bottom : parent.top
                spacing: 0

                TerminalSearchBar {
                    id: findBar

                    visible: root.findVisible
                    Layout.fillWidth: true
                    terminal: root.terminal
                    tabBarAtTop: root.tabBarVisible && root.appSettings.tabBarPosition === AppSettings.Top

                    onCloseRequested: root.hideFind()
                }

                Kirigami.InlineMessage {
                    objectName: "sessionErrorMessage"
                    Layout.fillWidth: true
                    position: Kirigami.InlineMessage.Position.Header
                    visible: text.length > 0
                    type: Kirigami.MessageType.Error
                    text: TextFormatting.plainTextToHtml(root.sessionModel.currentSession ? root.sessionModel.currentSession.errorString : "")
                }

                Kirigami.InlineMessage {
                    Layout.fillWidth: true
                    position: Kirigami.InlineMessage.Position.Header
                    visible: root.currentSession && root.currentSession.finished && !root.currentSession.errorString
                    type: root.currentSession && root.currentSession.exitCode !== 0 ? Kirigami.MessageType.Warning : Kirigami.MessageType.Information
                    text: root.currentSession && root.currentSession.exitCode !== 0 ? KI18n.i18nc("@info", "Process exited with status %1.", root.currentSession.exitCode) : KI18n.i18nc("@info", "Process finished.")
                }

                Kirigami.InlineMessage {
                    Layout.fillWidth: true
                    position: Kirigami.InlineMessage.Position.Header
                    visible: false
                    type: Kirigami.MessageType.Error
                    text: TextFormatting.plainTextToHtml(root.desktopIntegration.errorString)
                    showCloseButton: true

                    onTextChanged: visible = text.length > 0
                    onVisibleChanged: {
                        if (!visible && text.length > 0) {
                            root.desktopIntegration.clearError();
                        }
                    }
                }
            }

            TerminalPane {
                id: terminalPane

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: terminalMessages.bottom
                anchors.bottom: root.tabBarVisible && root.appSettings.tabBarPosition === AppSettings.Bottom ? terminalToolBar.top : parent.bottom
                applicationSession: root.sessionModel.currentSession

                onMultilinePasteRequested: (origin, text) => {
                    pasteDialog.targetSession = origin;
                    pasteDialog.pasteContent = text;
                    pasteDialog.open();
                }

                onContextMenuRequested: position => {
                    root.contextLinkUrl = terminal.hoveredLink;
                    webShortcuts.refresh(terminal.selectedText);
                    systemMenu.popup(root.terminalContextMenuItems());
                }

                onLinkActivated: url => root.desktopIntegration.openUrl(url)
                Component.onCompleted: Qt.callLater(root.focusTerminal)

                WebShortcutModel {
                    id: webShortcuts

                    onConfigurationError: message => root.showPassiveNotification(TextFormatting.plainTextToHtml(message))
                }
            }

            // custom-arch : fenêtre sans décoration KWin, redimensionnement par les bords
            Item {
                id: windowResizeHandles

                anchors.fill: parent
                z: 100
                visible: root.visibility !== Window.Maximized && root.visibility !== Window.FullScreen

                MouseArea {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 4
                    cursorShape: Qt.SizeHorCursor
                    onPressed: root.startSystemResize(Qt.LeftEdge)
                }
                MouseArea {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 4
                    cursorShape: Qt.SizeHorCursor
                    onPressed: root.startSystemResize(Qt.RightEdge)
                }
                MouseArea {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 4
                    cursorShape: Qt.SizeVerCursor
                    onPressed: root.startSystemResize(Qt.TopEdge)
                }
                MouseArea {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 4
                    cursorShape: Qt.SizeVerCursor
                    onPressed: root.startSystemResize(Qt.BottomEdge)
                }
                MouseArea {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    width: 8
                    height: 8
                    cursorShape: Qt.SizeFDiagCursor
                    onPressed: root.startSystemResize(Qt.LeftEdge | Qt.TopEdge)
                }
                MouseArea {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    width: 8
                    height: 8
                    cursorShape: Qt.SizeBDiagCursor
                    onPressed: root.startSystemResize(Qt.RightEdge | Qt.TopEdge)
                }
                MouseArea {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    width: 8
                    height: 8
                    cursorShape: Qt.SizeBDiagCursor
                    onPressed: root.startSystemResize(Qt.LeftEdge | Qt.BottomEdge)
                }
                MouseArea {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    width: 8
                    height: 8
                    cursorShape: Qt.SizeFDiagCursor
                    onPressed: root.startSystemResize(Qt.RightEdge | Qt.BottomEdge)
                }
            }
        }
    }

    Kirigami.PromptDialog {
        id: closeDialog

        objectName: "closeConfirmation"

        property double requestId: 0
        property int scope: SessionModel.Session
        property string sessionTitle
        property bool doNotAskAgain: false

        parent: Controls.Overlay.overlay
        anchors.centerIn: parent
        preferredWidth: Kirigami.Units.gridUnit * 28
        maximumWidth: Math.min(preferredWidth, absoluteMaximumWidth)
        closePolicy: Controls.Popup.CloseOnEscape
        dialogType: Kirigami.PromptDialog.Warning
        title: scope === SessionModel.Application ? KI18n.i18nc("@title:window", "Quit Kwi?") : scope === SessionModel.Window ? KI18n.i18nc("@title:window", "Close All Terminals?") : KI18n.i18nc("@title:window", "Close Terminal?")
        footer: PromptDialogFooter {
            id: closeDialogFooter

            actionRole: Controls.DialogButtonBox.DestructiveRole
            onRejected: closeDialog.reject()

            action: Kirigami.Action {
                text: closeDialog.scope === SessionModel.Application ? KI18n.i18nc("@action:button", "Quit Kwi") : closeDialog.scope === SessionModel.Window ? KI18n.i18nc("@action:button", "Close All Terminals") : KI18n.i18nc("@action:button", "Close Terminal")
                icon.name: "window-close"

                onTriggered: closeDialog.accept()
            }

            leadingComponent: Controls.CheckBox {
                objectName: "closeDoNotAskAgain"
                text: KI18n.i18nc("@option:check", "Do not ask again")
                enabled: !root.appSettings.isConfirmCloseRunningImmutable
                checked: closeDialog.doNotAskAgain

                onToggled: closeDialog.doNotAskAgain = checked
            }
        }

        Controls.Label {
            id: closeMessage

            objectName: "closeConfirmationMessage"
            Layout.fillWidth: true
            text: closeDialog.scope === SessionModel.Application ? KI18n.i18nc("@info", "Quitting will stop commands in all windows.") : closeDialog.scope === SessionModel.Window ? KI18n.i18nc("@info", "Closing this window will stop its running commands.") : KI18n.i18nc("@info", "Closing “%1” will stop its running command.", closeTitleMetrics.elidedText)
            textFormat: Text.PlainText
            wrapMode: Text.Wrap

            TextMetrics {
                id: closeTitleMetrics

                font: closeMessage.font
                text: closeDialog.sessionTitle
                elide: Text.ElideMiddle
                elideWidth: closeMessage.width
            }
        }

        onAboutToShow: doNotAskAgain = false
        onOpened: closeDialogFooter.focusCancel()
        onAccepted: {
            const acceptedRequest = requestId;
            requestId = 0;
            root.sessionModel.confirmClose(acceptedRequest, doNotAskAgain);
            root.focusTerminal();
        }

        onRejected: {
            const rejectedRequest = requestId;
            requestId = 0;

            if (rejectedRequest) {
                root.sessionModel.cancelClose(rejectedRequest);
            }

            root.focusTerminal();
        }
    }

    Kirigami.PromptDialog {
        id: pasteDialog

        objectName: "pasteConfirmation"

        property string pasteContent
        property var targetSession: null
        property bool doNotAskAgain: false

        parent: Controls.Overlay.overlay
        // Relies on Kirigami.Dialog's own x/y bindings for centering: they round to a whole
        // pixel, unlike anchors.centerIn, which must not be added here. A half-pixel position
        // made the preview's 1px native-style border vanish on one edge.
        preferredWidth: Kirigami.Units.gridUnit * 34
        contentBottomPadding: Kirigami.Units.smallSpacing
        closePolicy: Controls.Popup.CloseOnEscape
        dialogType: Kirigami.PromptDialog.Warning
        title: KI18n.i18nc("@title:window", "Paste Multiple Lines?")
        footer: PromptDialogFooter {
            id: pasteDialogFooter

            onRejected: pasteDialog.reject()

            action: Kirigami.Action {
                text: KI18n.i18nc("@action:button", "Paste")
                icon.name: "edit-paste"

                onTriggered: pasteDialog.accept()
            }

            leadingComponent: Controls.CheckBox {
                objectName: "pasteDoNotAskAgain"
                text: KI18n.i18nc("@option:check", "Do not ask again")
                enabled: !root.appSettings.isConfirmMultilinePasteImmutable
                checked: pasteDialog.doNotAskAgain

                onToggled: pasteDialog.doNotAskAgain = checked
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing

            Controls.Label {
                Layout.fillWidth: true
                text: KI18n.i18nc("@info", "Pasting this text may run commands.")
                wrapMode: Text.WordWrap
            }

            Controls.ScrollView {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(Kirigami.Units.gridUnit * 12, root.height / 3)
                contentWidth: availableWidth
                Controls.ScrollBar.horizontal.policy: Controls.ScrollBar.AlwaysOff

                Controls.TextArea {
                    objectName: "pastePreview"
                    text: TextFormatting.escapeBidiControls(pasteDialog.pasteContent.slice(0, 2000))
                    textFormat: TextEdit.PlainText
                    readOnly: true
                    font.family: root.appSettings.fontFamily
                    wrapMode: TextEdit.Wrap
                    Accessible.name: KI18n.i18nc("@info:accessibility", "Paste preview")
                }
            }

            Controls.Label {
                Layout.fillWidth: true
                visible: pasteDialog.pasteContent.length > 2000
                text: KI18n.i18ncp("@info", "Showing the first character.", "Showing the first %1 characters.", 2000)
                wrapMode: Text.WordWrap
            }
        }

        onAboutToShow: doNotAskAgain = false
        onOpened: pasteDialogFooter.focusCancel()
        onAccepted: {
            if (targetSession && targetSession === root.terminal.session) {
                if (doNotAskAgain) {
                    root.appSettings.confirmMultilinePaste = false;
                    root.appSettings.save();
                }

                targetSession.pasteApprovedText(pasteContent);
            }

            pasteContent = "";
            targetSession = null;
            root.focusTerminal();
        }

        onRejected: {
            pasteContent = "";
            targetSession = null;
            root.focusTerminal();
        }
    }

    Kirigami.PromptDialog {
        id: renameDialog

        objectName: "renameDialog"

        property TerminalSession targetSession: null

        parent: Controls.Overlay.overlay
        anchors.centerIn: parent
        preferredWidth: Kirigami.Units.gridUnit * 26
        closePolicy: Controls.Popup.CloseOnEscape
        title: KI18n.i18nc("@title:window", "Rename Tab")
        footer: PromptDialogFooter {
            onRejected: renameDialog.reject()

            action: Kirigami.Action {
                text: KI18n.i18nc("@action:button", "Rename")
                icon.name: "edit-rename"

                onTriggered: renameDialog.accept()
            }
        }

        ColumnLayout {
            Layout.fillWidth: true

            Controls.TextField {
                id: renameField

                objectName: "renameField"
                Layout.fillWidth: true
                maximumLength: 128
                placeholderText: KI18n.i18nc("@info:placeholder", "Automatic title")
                Accessible.name: KI18n.i18nc("@label:textbox", "Tab title")

                onAccepted: renameDialog.accept()
            }

            Controls.Label {
                Layout.fillWidth: true
                text: KI18n.i18nc("@info", "Leave empty to use the automatic title.")
                wrapMode: Text.WordWrap
            }
        }

        onOpened: {
            renameField.forceActiveFocus();
            renameField.selectAll();
        }

        onAccepted: {
            if (root.sessionModel.indexOf(targetSession) >= 0)
                targetSession.customTitle = renameField.text;
        }

        onClosed: {
            targetSession = null;
            root.focusTerminal();
        }
    }

    KirigamiDialogs.SearchDialog {
        id: chooserDialog

        objectName: "chooserDialog"

        property bool choosingLinks: false
        property var entries: []

        parent: Controls.Overlay.overlay
        height: Math.min(Kirigami.Units.gridUnit * 20, parent.height - topMargin - bottomMargin)
        model: entries.filter(entry => (entry.label + (choosingLinks ? " " + entry.url : "")).toLocaleLowerCase().includes(text.toLocaleLowerCase()))
        searchFieldPlaceholderText: choosingLinks ? KI18n.i18nc("@info:placeholder", "Filter links…") : KI18n.i18nc("@info:placeholder", "Filter tabs…")
        emptyText: choosingLinks ? (entries.length === 0 ? KI18n.i18nc("@info", "No links in the visible terminal output.") : KI18n.i18nc("@info", "No matching links.")) : KI18n.i18nc("@info", "No matching tabs.")

        footer: Controls.DialogButtonBox {
            visible: chooserDialog.choosingLinks

            Controls.Button {
                objectName: "copyLinkButton"
                Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.ActionRole
                enabled: chooserDialog.currentItem !== null
                text: KI18n.i18nc("@action:button", "Copy Link")
                icon.name: "edit-copy"

                onClicked: {
                    root.terminal.copyLink((chooserDialog.currentItem as ChooserDelegate).modelData.url);
                    chooserDialog.close();
                }
            }
        }

        component ChooserDelegate: Controls.ItemDelegate {
            id: chooserDelegate

            required property int index
            required property var modelData

            width: ListView.view.width
            text: modelData.label
            Accessible.description: chooserDialog.choosingLinks ? (modelData.url?.toString() ?? "") : ""
            highlighted: ListView.isCurrentItem

            contentItem: KirigamiDelegates.TitleSubtitle {
                title: chooserDelegate.text
                subtitle: chooserDialog.choosingLinks ? (chooserDelegate.modelData.url?.toString() ?? "") : ""
                selected: chooserDelegate.highlighted || chooserDelegate.down
                font: chooserDelegate.font
                textFormat: Text.PlainText
            }

            onClicked: root.chooseEntry(modelData)
        }

        delegate: ChooserDelegate {}

        onAccepted: {
            if (currentItem)
                (currentItem as ChooserDelegate).clicked();
        }

        onClosed: root.focusTerminal()
    }

    Dialogs.FileDialog {
        id: saveDialog

        objectName: "saveOutputDialog"

        property var targetSession: null

        title: KI18n.i18nc("@title:window", "Save Terminal Output")
        fileMode: Dialogs.FileDialog.SaveFile
        defaultSuffix: "txt"
        nameFilters: [KI18n.i18nc("@item:inlistbox", "Text files (*.txt)"), KI18n.i18nc("@item:inlistbox", "All files (*)")]

        onAccepted: {
            root.desktopIntegration.saveOutput(selectedFile, targetSession);
            targetSession = null;
            root.focusTerminal();
        }

        onRejected: {
            targetSession = null;
            root.focusTerminal();
        }
    }
}
