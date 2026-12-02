#include "ipc_bridge.h"

#include <QApplication>
#include <QClipboard>
#include <QCoreApplication>
#include <QDebug>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileDialog>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QStandardPaths>
#include <QSystemTrayIcon>
#include <QUrl>

#include <unistd.h>

IpcBridge::IpcBridge(QObject *parent)
    : QObject(parent)
    , m_socket(new QLocalSocket(this))
    , m_reconnectTimer(new QTimer(this))
{
    connect(m_socket, &QLocalSocket::connected, this, &IpcBridge::onSocketConnected);
    connect(m_socket, &QLocalSocket::disconnected, this, &IpcBridge::onSocketDisconnected);
#if QT_VERSION >= QT_VERSION_CHECK(5, 15, 0)
    connect(m_socket, &QLocalSocket::errorOccurred, this, &IpcBridge::onSocketError);
#else
    connect(m_socket, QOverload<QLocalSocket::LocalSocketError>::of(&QLocalSocket::error),
            this, &IpcBridge::onSocketError);
#endif
    connect(m_socket, &QLocalSocket::readyRead, this, &IpcBridge::onReadyRead);

    m_reconnectTimer->setInterval(1500);
    m_reconnectTimer->setSingleShot(true);
    connect(m_reconnectTimer, &QTimer::timeout, this, &IpcBridge::tryReconnect);
}

IpcBridge::~IpcBridge()
{
    if (m_socket) {
        m_socket->abort();
    }
}

bool IpcBridge::trayAvailable() const
{
    return QSystemTrayIcon::isSystemTrayAvailable();
}

bool IpcBridge::isSnap() const
{
    return !qEnvironmentVariable("SNAP").isEmpty();
}

QString IpcBridge::resolveSocketPath() const
{
    QString runtimeDir = qEnvironmentVariable("XDG_RUNTIME_DIR");
    if (runtimeDir.isEmpty()) {
        runtimeDir = QStringLiteral("/tmp/whatsut-%1").arg(static_cast<qulonglong>(::getuid()));
    }
    return QDir(runtimeDir).filePath(QStringLiteral("whatsut.sock"));
}

void IpcBridge::maybeSpawnDaemon()
{
    if (m_spawnAttempted || m_quitting) {
        return;
    }
    m_spawnAttempted = true;

    QStringList candidates;
    candidates << QDir(QCoreApplication::applicationDirPath()).filePath(QStringLiteral("whatsut-daemon"));
    const QString snapDir = qEnvironmentVariable("SNAP");
    if (!snapDir.isEmpty()) {
        candidates << QDir(snapDir).filePath(QStringLiteral("usr/bin/whatsut-daemon"));
    }
    const QString inPath = QStandardPaths::findExecutable(QStringLiteral("whatsut-daemon"));
    if (!inPath.isEmpty()) {
        candidates << inPath;
    }

    for (const QString &daemonPath : candidates) {
        if (QFileInfo::exists(daemonPath) && QFileInfo(daemonPath).isExecutable()) {
            qInfo() << "[ui] starting whatsut-daemon:" << daemonPath;
            QProcess::startDetached(daemonPath, QStringList());
            return;
        }
    }
    qWarning() << "[ui] whatsut-daemon not found in" << candidates;
}

void IpcBridge::connectToDaemon()
{
    if (m_quitting) {
        return;
    }
    if (m_socket->state() == QLocalSocket::ConnectedState ||
        m_socket->state() == QLocalSocket::ConnectingState) {
        return;
    }
    const QString path = resolveSocketPath();
    if (!QFile::exists(path)) {
        maybeSpawnDaemon();
    }
    m_socket->connectToServer(path);
}

void IpcBridge::tryReconnect()
{
    if (!m_quitting) {
        connectToDaemon();
    }
}

void IpcBridge::onSocketConnected()
{
    m_reconnectTimer->stop();
    m_readBuffer.clear();
    if (!m_daemonConnected) {
        m_daemonConnected = true;
        emit daemonConnectedChanged();
    }
    call(QStringLiteral("get_status"));
}

void IpcBridge::onSocketDisconnected()
{
    if (m_daemonConnected) {
        m_daemonConnected = false;
        emit daemonConnectedChanged();
    }
    if (!m_quitting) {
        m_spawnAttempted = false;
        m_reconnectTimer->start();
    }
}

void IpcBridge::onSocketError(QLocalSocket::LocalSocketError socketError)
{
    if (m_quitting) {
        return;
    }
    if (socketError == QLocalSocket::ServerNotFoundError ||
        socketError == QLocalSocket::ConnectionRefusedError) {
        maybeSpawnDaemon();
    }
    if (m_daemonConnected) {
        m_daemonConnected = false;
        emit daemonConnectedChanged();
    }
    if (!m_reconnectTimer->isActive()) {
        m_reconnectTimer->start();
    }
}

int IpcBridge::call(const QString &method, const QVariantMap &params)
{
    const int id = m_nextId++;
    if (m_socket->state() != QLocalSocket::ConnectedState) {
        QTimer::singleShot(0, this, [this, id]() {
            emit rpcError(id, QStringLiteral("Brak połączenia z demonem WhatsUT"));
        });
        return id;
    }

    QJsonObject req;
    req.insert(QStringLiteral("jsonrpc"), QStringLiteral("2.0"));
    req.insert(QStringLiteral("id"), id);
    req.insert(QStringLiteral("method"), method);
    if (!params.isEmpty()) {
        req.insert(QStringLiteral("params"), QJsonObject::fromVariantMap(params));
    }

    QByteArray payload = QJsonDocument(req).toJson(QJsonDocument::Compact);
    payload.append('\n');
    m_socket->write(payload);
    m_socket->flush();
    return id;
}

void IpcBridge::onReadyRead()
{
    m_readBuffer.append(m_socket->readAll());
    while (true) {
        const int nl = m_readBuffer.indexOf('\n');
        if (nl < 0) {
            break;
        }
        const QByteArray line = m_readBuffer.left(nl).trimmed();
        m_readBuffer.remove(0, nl + 1);
        if (!line.isEmpty()) {
            handleJsonLine(line);
        }
    }
}

void IpcBridge::handleJsonLine(const QByteArray &line)
{
    QJsonParseError parseErr;
    const QJsonDocument doc = QJsonDocument::fromJson(line, &parseErr);
    if (parseErr.error != QJsonParseError::NoError || !doc.isObject()) {
        qWarning() << "[ui] invalid JSON from daemon:" << parseErr.errorString();
        return;
    }

    const QJsonObject obj = doc.object();

    // JSON-RPC Notification (no id, has method)
    if (obj.contains(QStringLiteral("method")) && !obj.contains(QStringLiteral("id"))) {
        const QString method = obj.value(QStringLiteral("method")).toString();
        const QVariantMap params = obj.value(QStringLiteral("params")).toObject().toVariantMap();

        if (method == QStringLiteral("status_changed")) {
            updateStatusFromMap(params);
        } else if (method == QStringLiteral("network_changed")) {
            const QString prev = params.value(QStringLiteral("previous")).toString();
            const QString curr = params.value(QStringLiteral("current")).toString();
            if (m_networkType != curr) {
                m_networkType = curr;
                emit waStatusChanged();
            }
            emit networkChanged(prev, curr);
        } else if (method == QStringLiteral("new_message")) {
            emit newMessage(params);
        } else if (method == QStringLiteral("media_updated")) {
            emit mediaUpdated(params);
        } else if (method == QStringLiteral("chats_updated")) {
            emit chatsUpdated();
        } else if (method == QStringLiteral("chat_deleted")) {
            emit chatDeleted(params.value(QStringLiteral("jid")).toString());
        } else if (method == QStringLiteral("history_synced")) {
            QStringList jids;
            const QVariantList rawList = params.value(QStringLiteral("chat_jids")).toList();
            for (const QVariant &v : rawList) {
                jids.append(v.toString());
            }
            emit historySynced(jids);
        } else if (method == QStringLiteral("pairing_success")) {
            emit pairingSuccess(params.value(QStringLiteral("jid")).toString());
        } else if (method == QStringLiteral("pairing_error")) {
            emit pairingError(params.value(QStringLiteral("message")).toString());
        } else if (method == QStringLiteral("qr_code")) {
            const QString b64 = params.value(QStringLiteral("image_b64")).toString();
            const int timeoutSec = params.value(QStringLiteral("timeout_sec"), 20).toInt();
            if (!b64.isEmpty()) {
                emit qrCodeUpdated(QStringLiteral("data:image/png;base64,") + b64, timeoutSec);
            }
        } else if (method == QStringLiteral("qr_timeout")) {
            emit qrTimeout(params.value(QStringLiteral("reason")).toString());
        } else if (method == QStringLiteral("presence_updated")) {
            emit presenceUpdated(params);
        } else if (method == QStringLiteral("receipt_updated")) {
            emit receiptUpdated(params);
        } else if (method == QStringLiteral("reaction_updated")) {
            emit reactionUpdated(params);
        } else if (method == QStringLiteral("call_state_changed")) {
            emit callStateChanged(params);
        }
        return;
    }

    // JSON-RPC Response
    const int id = obj.value(QStringLiteral("id")).toInt(-1);
    if (obj.contains(QStringLiteral("error")) && obj.value(QStringLiteral("error")).isObject()) {
        const QString msg = obj.value(QStringLiteral("error")).toObject().value(QStringLiteral("message")).toString();
        emit rpcError(id, msg);
        return;
    }

    const QJsonValue resVal = obj.value(QStringLiteral("result"));
    const QVariant result = resVal.toVariant();
    if (resVal.isObject()) {
        const QVariantMap map = resVal.toObject().toVariantMap();
        if (map.contains(QStringLiteral("logged_in")) && map.contains(QStringLiteral("network_type"))) {
            updateStatusFromMap(map);
        }
    }
    emit rpcResult(id, result);
}

void IpcBridge::updateStatusFromMap(const QVariantMap &map)
{
    const QString myRev = qEnvironmentVariable("SNAP_REVISION");
    const QString daemonRev = map.value(QStringLiteral("snap_revision")).toString();
    auto parseRevNum = [](const QString &rev) -> int {
        QString digits = rev;
        if (digits.startsWith(QLatin1Char('x')) || digits.startsWith(QLatin1Char('X'))) {
            digits.remove(0, 1);
        }
        bool ok = false;
        int n = digits.toInt(&ok);
        return ok ? n : -1;
    };
    const int myNum = parseRevNum(myRev);
    const int daemonNum = parseRevNum(daemonRev);
    const bool daemonIsOlder = daemonRev.isEmpty() || (myNum > 0 && daemonNum > 0 && daemonNum < myNum);
    if (!myRev.isEmpty() && daemonIsOlder && !m_revisionRestarted && !m_quitting) {
        m_revisionRestarted = true;
        qWarning() << "[ui] stale whatsut-daemon revision detected (" << daemonRev
                   << "vs" << myRev << "); restarting daemon...";
        call(QStringLiteral("shutdown"));
        m_socket->waitForBytesWritten(150);
        m_socket->disconnectFromServer();
        m_spawnAttempted = false;
        QTimer::singleShot(450, this, &IpcBridge::tryReconnect);
        return;
    }

    bool changed = false;
    const bool conn = map.value(QStringLiteral("connected")).toBool();
    const bool logged = map.value(QStringLiteral("logged_in")).toBool();
    const QString jid = map.value(QStringLiteral("jid")).toString();
    const QString net = map.value(QStringLiteral("network_type")).toString();
    const int unread = map.contains(QStringLiteral("total_unread"))
                           ? map.value(QStringLiteral("total_unread")).toInt()
                           : m_totalUnread;

    if (m_waConnected != conn) { m_waConnected = conn; changed = true; }
    if (m_loggedIn != logged) { m_loggedIn = logged; changed = true; }
    if (m_ownJid != jid) { m_ownJid = jid; changed = true; }
    if (!net.isEmpty() && m_networkType != net) { m_networkType = net; changed = true; }
    if (m_totalUnread != unread) { m_totalUnread = unread; changed = true; }

    if (changed) {
        emit waStatusChanged();
    }
}

void IpcBridge::copyToClipboard(const QString &text)
{
    if (QClipboard *cb = QApplication::clipboard()) {
        cb->setText(text);
    }
}

QString IpcBridge::formatFileSize(qint64 bytes) const
{
    if (bytes <= 0) {
        return QStringLiteral("0 B");
    }
    if (bytes < 1024) {
        return QStringLiteral("%1 B").arg(bytes);
    }
    if (bytes < 1024 * 1024) {
        return QStringLiteral("%1 KB").arg(QString::number(bytes / 1024.0, 'f', 1));
    }
    return QStringLiteral("%1 MB").arg(QString::number(bytes / (1024.0 * 1024.0), 'f', 1));
}

bool IpcBridge::openLocalFile(const QString &path) const
{
    if (path.isEmpty()) {
        return false;
    }
    return QDesktopServices::openUrl(QUrl::fromLocalFile(path));
}

QString IpcBridge::pickFile(const QString &mediaType)
{
    QString title = QStringLiteral("Wybierz plik");
    QString filter = QStringLiteral("Wszystkie pliki (*)");
    QString startDir = QStandardPaths::writableLocation(QStandardPaths::HomeLocation);

    if (mediaType == QStringLiteral("image")) {
        title = QStringLiteral("Wybierz zdjęcie");
        filter = QStringLiteral("Obrazy (*.png *.jpg *.jpeg *.webp *.gif);;Wszystkie pliki (*)");
        const QString picDir = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
        if (!picDir.isEmpty()) startDir = picDir;
    } else if (mediaType == QStringLiteral("video")) {
        title = QStringLiteral("Wybierz wideo");
        filter = QStringLiteral("Wideo (*.mp4 *.mkv *.mov *.webm *.3gp);;Wszystkie pliki (*)");
        const QString movDir = QStandardPaths::writableLocation(QStandardPaths::MoviesLocation);
        if (!movDir.isEmpty()) startDir = movDir;
    } else if (mediaType == QStringLiteral("audio")) {
        title = QStringLiteral("Wybierz plik audio");
        filter = QStringLiteral("Audio (*.ogg *.opus *.mp3 *.m4a *.wav *.aac *.flac);;Wszystkie pliki (*)");
        const QString musDir = QStandardPaths::writableLocation(QStandardPaths::MusicLocation);
        if (!musDir.isEmpty()) startDir = musDir;
    } else if (mediaType == QStringLiteral("document")) {
        title = QStringLiteral("Wybierz dokument");
        filter = QStringLiteral("Dokumenty (*.pdf *.doc *.docx *.odt *.xls *.xlsx *.txt *.zip *.tar.gz);;Wszystkie pliki (*)");
        const QString docDir = QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation);
        if (!docDir.isEmpty()) startDir = docDir;
    }

    return QFileDialog::getOpenFileName(nullptr, title, startDir, filter);
}

QString IpcBridge::urlToLocalFile(const QUrl &url) const
{
    if (url.isLocalFile()) {
        return url.toLocalFile();
    }
    return url.toString();
}

QString IpcBridge::detectMediaType(const QString &filePath) const
{
    const QString ext = QFileInfo(filePath).suffix().toLower();
    if (ext == QStringLiteral("jpg") || ext == QStringLiteral("jpeg") ||
        ext == QStringLiteral("png") || ext == QStringLiteral("webp") ||
        ext == QStringLiteral("gif")) {
        return QStringLiteral("image");
    }
    if (ext == QStringLiteral("mp4") || ext == QStringLiteral("mkv") ||
        ext == QStringLiteral("mov") || ext == QStringLiteral("webm") ||
        ext == QStringLiteral("3gp")) {
        return QStringLiteral("video");
    }
    if (ext == QStringLiteral("ogg") || ext == QStringLiteral("opus") ||
        ext == QStringLiteral("mp3") || ext == QStringLiteral("m4a") ||
        ext == QStringLiteral("wav") || ext == QStringLiteral("aac") ||
        ext == QStringLiteral("flac")) {
        return QStringLiteral("audio");
    }
    return QStringLiteral("document");
}

void IpcBridge::requestShowWindow()
{
    emit showWindowRequested();
}

void IpcBridge::quitApplication()
{
    if (m_quitting) {
        return;
    }
    m_quitting = true;
    m_reconnectTimer->stop();
    if (m_socket->state() == QLocalSocket::ConnectedState) {
        call(QStringLiteral("shutdown"));
        m_socket->waitForBytesWritten(150);
    }
    QTimer::singleShot(60, qApp, &QCoreApplication::quit);
}
