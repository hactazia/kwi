// SPDX-FileCopyrightText: 2026 Kwi contributors
// SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL

#include "SystemMenu.h"

#include <QAction>
#include <QCursor>
#include <QEvent>
#include <QGuiApplication>
#include <QIcon>
#include <QKeySequence>
#include <QMenu>
#include <QTimer>
#include <QVariantMap>

SystemMenu::SystemMenu(QObject *parent)
    : QObject{parent}
{
    qApp->installEventFilter(this);
}

SystemMenu::~SystemMenu()
{
    qApp->removeEventFilter(this);
    delete m_pendingMenu;
}

bool SystemMenu::eventFilter(QObject *watched, QEvent *event)
{
    switch (event->type()) {
    case QEvent::MouseButtonPress:
        m_mouseButtonDown = true;
        break;
    case QEvent::MouseButtonRelease:
        m_mouseButtonDown = false;
        if (m_pendingMenu) {
            QMenu *menu = m_pendingMenu;
            const QPoint position = m_pendingPosition;
            m_pendingMenu.clear();
            QTimer::singleShot(0, menu, [menu, position]() {
                menu->popup(position);
            });
        }
        break;
    default:
        break;
    }

    return QObject::eventFilter(watched, event);
}

bool SystemMenu::isOpen() const
{
    return m_open;
}

void SystemMenu::setOpen(bool open)
{
    if (m_open == open) {
        return;
    }

    m_open = open;
    Q_EMIT openChanged();
}

void SystemMenu::popup(const QVariantList &items)
{
    popupAt(items, QCursor::pos());
}

void SystemMenu::popupAt(const QVariantList &items, const QPoint &position)
{
    if (m_open) {
        return;
    }

    auto *menu = new QMenu{};
    menu->setObjectName(QStringLiteral("systemContextMenu"));
    menu->setAttribute(Qt::WA_DeleteOnClose);
    populate(menu, items);

    connect(menu, &QMenu::aboutToHide, this, [this]() {
        setOpen(false);
    });

    setOpen(true);

    // Si le menu est demandé pendant un appui souris (clic droit du terminal),
    // attendre le relâchement avant de l'afficher : sinon l'événement de
    // relâchement peut activer une entrée ou laisser l'élément appuyé.
    if (m_mouseButtonDown) {
        m_pendingMenu = menu;
        m_pendingPosition = position;
    } else {
        QTimer::singleShot(0, menu, [menu, position]() {
            menu->popup(position);
        });
    }
}

void SystemMenu::populate(QMenu *menu, const QVariantList &items)
{
    for (const QVariant &entry : items) {
        const QVariantMap item{entry.toMap()};

        if (item.value(QStringLiteral("separator")).toBool()) {
            QAction *separator = menu->addSeparator();
            separator->setVisible(item.value(QStringLiteral("visible"), true).toBool());
            continue;
        }

        if (item.contains(QStringLiteral("items"))) {
            QMenu *submenu = menu->addMenu(item.value(QStringLiteral("title")).toString());
            const QString iconName{item.value(QStringLiteral("icon")).toString()};
            if (!iconName.isEmpty()) {
                submenu->setIcon(QIcon::fromTheme(iconName));
            }
            populate(submenu, item.value(QStringLiteral("items")).toList());
            continue;
        }

        QAction *action = menu->addAction(item.value(QStringLiteral("text")).toString());
        const QString iconName{item.value(QStringLiteral("icon")).toString()};
        if (!iconName.isEmpty()) {
            action->setIcon(QIcon::fromTheme(iconName));
        }

        const QString shortcut{item.value(QStringLiteral("shortcut")).toString()};
        if (!shortcut.isEmpty()) {
            action->setShortcut(QKeySequence::fromString(shortcut));
        }

        action->setEnabled(item.value(QStringLiteral("enabled"), true).toBool());
        action->setVisible(item.value(QStringLiteral("visible"), true).toBool());

        const bool checkable{item.value(QStringLiteral("checkable")).toBool()};
        action->setCheckable(checkable);
        if (checkable) {
            action->setChecked(item.value(QStringLiteral("checked")).toBool());
        }

        if (item.contains(QStringLiteral("action"))) {
            QObject *target{item.value(QStringLiteral("action")).value<QObject *>()};
            if (target) {
                connect(action, &QAction::triggered, this, [target]() {
                    QMetaObject::invokeMethod(target, "trigger", Qt::QueuedConnection);
                });
            }
        } else {
            const QString id{item.value(QStringLiteral("id")).toString()};
            if (!id.isEmpty()) {
                connect(action, &QAction::triggered, this, [this, id]() {
                    Q_EMIT triggered(id);
                });
            }
        }
    }
}
