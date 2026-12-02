#include <QAction>
#include <QApplication>
#include <QDir>
#include <QFileInfo>
#include <QFont>
#include <QFontDatabase>
#include <QIcon>
#include <QMenu>
#include <QPainter>
#include <QPixmap>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QSystemTrayIcon>
#include <QUrl>

#include "ipc_bridge.h"

namespace {

QString configureColorEmojiSupport(const QApplication &app)
{
    QString emojiFamily;
    QStringList fontPaths;

    const QString snapDir = qEnvironmentVariable("SNAP");
    if (!snapDir.isEmpty()) {
        fontPaths << QDir(snapDir).filePath(QStringLiteral("kf5/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf"));
        fontPaths << QDir(snapDir).filePath(QStringLiteral("usr/share/fonts/truetype/noto/NotoColorEmoji.ttf"));
    }
    fontPaths << QStringLiteral("/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf");
    fontPaths << QStringLiteral("/usr/share/fonts/noto-color-emoji/NotoColorEmoji.ttf");

    for (const QString &path : fontPaths) {
        if (QFileInfo::exists(path)) {
            const int fontId = QFontDatabase::addApplicationFont(path);
            if (fontId >= 0) {
                const QStringList families = QFontDatabase::applicationFontFamilies(fontId);
                if (!families.isEmpty()) {
                    emojiFamily = families.first();
                    break;
                }
            }
        }
    }

    if (emojiFamily.isEmpty()) {
        QFontDatabase db;
        const QStringList preferred = {
            QStringLiteral("Noto Color Emoji"),
            QStringLiteral("Twemoji"),
            QStringLiteral("EmojiOne Color"),
            QStringLiteral("Segoe UI Emoji"),
        };
        for (const QString &fam : preferred) {
            if (db.hasFamily(fam)) {
                emojiFamily = fam;
                break;
            }
        }
    }

    if (!emojiFamily.isEmpty()) {
        const QStringList fallbacks = { emojiFamily };
        const QString appFam = app.font().family();
        if (!appFam.isEmpty() && appFam != emojiFamily) {
            QFont::insertSubstitutions(appFam, fallbacks);
        }
        QFont::insertSubstitutions(QStringLiteral("Sans Serif"), fallbacks);
        QFont::insertSubstitutions(QStringLiteral("sans-serif"), fallbacks);
        QFont::insertSubstitutions(QStringLiteral("Noto Sans"), fallbacks);
        QFont::insertSubstitutions(QStringLiteral("Ubuntu"), fallbacks);
        QFont::insertSubstitutions(QStringLiteral("DejaVu Sans"), fallbacks);
    }

    return emojiFamily;
}

QIcon buildTrayIcon(int unreadCount)
{
    QIcon baseIcon(QStringLiteral(":/assets/logo.svg"));
    if (unreadCount <= 0) {
        return baseIcon;
    }

    QPixmap pm = baseIcon.pixmap(64, 64);
    if (pm.isNull()) {
        return baseIcon;
    }

    QPainter p(&pm);
    p.setRenderHint(QPainter::Antialiasing, true);

    const QString label = unreadCount > 99 ? QStringLiteral("99+") : QString::number(unreadCount);
    const int badgeH = 26;
    const int badgeW = qMax(badgeH, label.length() * 12 + 12);
    const QRect badgeRect(pm.width() - badgeW - 1, pm.height() - badgeH - 1, badgeW, badgeH);

    p.setPen(QPen(Qt::white, 2.5));
    p.setBrush(QColor(QStringLiteral("#E95420")));
    p.drawRoundedRect(badgeRect, badgeH / 2.0, badgeH / 2.0);

    QFont f = p.font();
    f.setBold(true);
    f.setPixelSize(label.length() > 2 ? 13 : 15);
    p.setFont(f);
    p.setPen(Qt::white);
    p.drawText(badgeRect, Qt::AlignCenter, label);
    p.end();

    return QIcon(pm);
}

} // namespace

int main(int argc, char *argv[])
{
    QCoreApplication::setAttribute(Qt::AA_EnableHighDpiScaling);
    QCoreApplication::setAttribute(Qt::AA_UseHighDpiPixmaps);

    QApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("whatsut"));
    app.setApplicationDisplayName(QStringLiteral("WhatsUT"));
    app.setApplicationVersion(QStringLiteral("0.1.5"));
    app.setOrganizationName(QStringLiteral("WhatsUT"));
    app.setDesktopFileName(QStringLiteral("whatsut"));
    app.setWindowIcon(QIcon(QStringLiteral(":/assets/logo.svg")));

    // Keep Qt's crisp distance-field renderer globally (avoids stretched spacing on fractional HiDPI),
    // while emoji-bearing QML Text items opt into Text.NativeRendering using Noto Color Emoji.
    QFont defaultFont = app.font();
    defaultFont.setHintingPreference(QFont::PreferNoHinting);
    app.setFont(defaultFont);
    const QString emojiFamily = configureColorEmojiSupport(app);

    if (qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_STYLE")) {
        QQuickStyle::setStyle(QStringLiteral("Material"));
    }

    IpcBridge bridge;
    bridge.setEmojiFontFamily(emojiFamily);

    QSystemTrayIcon *tray = nullptr;
    QAction *statusAction = nullptr;
    if (QSystemTrayIcon::isSystemTrayAvailable()) {
        app.setQuitOnLastWindowClosed(false);

        tray = new QSystemTrayIcon(buildTrayIcon(0), &app);
        tray->setToolTip(QStringLiteral("WhatsUT"));

        auto *trayMenu = new QMenu();
        QAction *openAction = trayMenu->addAction(QStringLiteral("Otwórz WhatsUT"));
        QObject::connect(openAction, &QAction::triggered, &bridge, &IpcBridge::requestShowWindow);

        statusAction = trayMenu->addAction(QStringLiteral("Łączenie z demonem..."));
        statusAction->setEnabled(false);

        trayMenu->addSeparator();
        QAction *quitAction = trayMenu->addAction(QStringLiteral("Wyjdź"));
        QObject::connect(quitAction, &QAction::triggered, &bridge, &IpcBridge::quitApplication);

        tray->setContextMenu(trayMenu);
        QObject::connect(tray, &QSystemTrayIcon::activated, &bridge,
                         [&bridge](QSystemTrayIcon::ActivationReason reason) {
                             if (reason == QSystemTrayIcon::Trigger ||
                                 reason == QSystemTrayIcon::DoubleClick) {
                                 bridge.requestShowWindow();
                             }
                         });

        auto refreshTray = [tray, statusAction, &bridge]() {
            const int unread = bridge.totalUnread();
            tray->setIcon(buildTrayIcon(unread));

            QString statusText;
            if (!bridge.daemonConnected()) {
                statusText = QStringLiteral("Łączenie z demonem...");
            } else if (!bridge.loggedIn()) {
                statusText = QStringLiteral("Gotowy do parowania");
            } else if (bridge.waConnected()) {
                statusText = QStringLiteral("Połączono z WhatsApp");
            } else {
                statusText = QStringLiteral("Łączenie z WhatsApp...");
            }
            if (statusAction) {
                statusAction->setText(statusText);
            }

            if (unread > 0) {
                tray->setToolTip(QStringLiteral("WhatsUT — %1 nieprzeczytanych").arg(unread));
            } else {
                tray->setToolTip(QStringLiteral("WhatsUT — %1").arg(statusText));
            }
        };

        QObject::connect(&bridge, &IpcBridge::daemonConnectedChanged, &app, refreshTray);
        QObject::connect(&bridge, &IpcBridge::waStatusChanged, &app, refreshTray);
        tray->show();
    }

    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("WhatsutBridge"), &bridge);
    engine.load(QUrl(QStringLiteral("qrc:/qml/Main.qml")));

    if (engine.rootObjects().isEmpty()) {
        return 1;
    }

    bridge.connectToDaemon();
    return app.exec();
}
