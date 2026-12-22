// SPDX-FileCopyrightText: 2026 Kwi contributors
// SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL

#pragma once

#include <QObject>
#include <QPoint>
#include <QPointer>
#include <QVariantList>
#include <QtQmlIntegration/qqmlintegration.h>

class QEvent;
class QMenu;

// custom-arch : menus contextuels rendus par un vrai QMenu (Qt Widgets), donc
// peints par le style Breeze système (mêmes ombres, coins, opacité que Plasma).
class SystemMenu : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool open READ isOpen NOTIFY openChanged)

public:
    explicit SystemMenu(QObject *parent = nullptr);
    ~SystemMenu() override;

    [[nodiscard]] bool isOpen() const;

    Q_INVOKABLE void popup(const QVariantList &items);
    Q_INVOKABLE void popupAt(const QVariantList &items, const QPoint &position);

Q_SIGNALS:
    void openChanged();
    void triggered(const QString &id);

private:
    void populate(QMenu *menu, const QVariantList &items);
    void setOpen(bool open);
    bool eventFilter(QObject *watched, QEvent *event) override;

    bool m_open{false};
    bool m_mouseButtonDown{false};
    QPointer<QMenu> m_pendingMenu;
    QPoint m_pendingPosition;
};
