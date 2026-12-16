// SPDX-License-Identifier: GPL-3.0-only
#include "backend.h"
#include <QJsonDocument>
#include <QJsonArray>
#include <QJsonObject>
#include <QLocalSocket>
#include <QSaveFile>
#include <iostream>
#include <pwd.h>

namespace {
using Json = QJsonObject;
constexpr int timeoutMs = 30000;
struct Failure { QString event, message; };

void sendEvent(const Json &event) {
    std::cout << QJsonDocument(event).toJson(QJsonDocument::Compact).constData() << std::endl;
}

QString defaultUser() {
    auto name = qEnvironmentVariable("CLAVIS_GREETER_USER").trimmed();
    if (!name.isEmpty()) return name;
    setpwent();
    while (auto *entry = getpwent()) {
        if (entry->pw_uid >= 1000 && entry->pw_uid < 60000 &&
            !QByteArray(entry->pw_shell).contains("nologin")) {
            name = QString::fromLocal8Bit(entry->pw_name);
            break;
        }
    }
    endpwent();
    return name.isEmpty() ? qEnvironmentVariable("USER") : name;
}

// greetd-ipc(7): native-endian uint32 length, then exactly that many UTF-8 bytes.
class Client {
    QLocalSocket socket;
    [[noreturn]] void ioError() const {
        if (socket.error() == QLocalSocket::PeerClosedError)
            throw Failure{"auth_error", "greetd closed the connection unexpectedly"};
        throw Failure{"fatal", "cannot reach greetd: " + socket.errorString()};
    }
    QByteArray readExactly(int size) {
        QByteArray bytes;
        while (bytes.size() < size) {
            if (!socket.bytesAvailable() && !socket.waitForReadyRead(timeoutMs)) ioError();
            auto chunk = socket.read(size - bytes.size());
            if (chunk.isEmpty()) ioError();
            bytes += chunk;
        }
        return bytes;
    }
public:
    explicit Client(const QString &path) {
        socket.connectToServer(path);
        if (!socket.waitForConnected(timeoutMs)) ioError();
    }
    Json request(const Json &message) {
        auto data = QJsonDocument(message).toJson(QJsonDocument::Compact);
        quint32 size = data.size();
        data.prepend(reinterpret_cast<const char *>(&size), sizeof(size));
        if (socket.write(data) != data.size()) ioError();
        while (socket.bytesToWrite())
            if (!socket.waitForBytesWritten(timeoutMs)) ioError();
        const auto header = readExactly(sizeof(size));
        memcpy(&size, header.constData(), sizeof(size));
        if (!size || size > (1u << 20))
            throw Failure{"auth_error", "implausible payload length: " + QString::number(size)};
        const auto reply = QJsonDocument::fromJson(readExactly(size));
        if (!reply.isObject()) throw Failure{"auth_error", "malformed JSON from greetd"};
        return reply.object();
    }
};

QString description(const Json &reply) {
    auto text = reply["description"].toString();
    return text.isEmpty() ? reply["error_type"].toString("error") : text;
}

void authenticate(Client &client, const QString &user, const QString &password) {
    auto response = client.request({{"type", "create_session"}, {"username", user}});
    bool answered = false;
    for (int turn = 0; turn < 8; ++turn) {
        const auto type = response.value("type").toString();
        if (type == "success") return;
        if (type == "error") throw Failure{"auth_error", description(response)};
        if (type != "auth_message") throw Failure{"auth_error", "unexpected greetd response"};
        const auto kind = response.value("auth_message_type").toString();
        sendEvent({{"event", "prompt"}, {"kind", kind}, {"message", response.value("auth_message").toString()}});
        Json answer{{"type", "post_auth_message_response"}};
        if (kind == "secret" || kind == "visible") {
            if (answered) throw Failure{"auth_error", "greetd requested the password more than once"};
            answer["response"] = password;
            answered = true;
        } else if (kind != "info" && kind != "error") {
            throw Failure{"auth_error", "unexpected greetd prompt"};
        }
        response = client.request(answer);
    }
    throw Failure{"auth_error", "too many authentication round trips"};
}

void login(const QString &path, const Json &message) {
    const auto user = message["username"].toString().trimmed();
    if (user.isEmpty()) throw Failure{"auth_error", "请输入用户名"};
    Client client(path);
    authenticate(client, user, message["password"].toString());
    auto reply = client.request({{"type", "start_session"}, {"cmd", QJsonArray{"niri-session"}},
        {"env", QJsonArray{"XDG_SESSION_TYPE=wayland", "XDG_CURRENT_DESKTOP=niri", "XDG_SESSION_DESKTOP=niri"}}});
    if (reply.value("type") != "success") throw Failure{"auth_error", description(reply)};
    const auto marker = qEnvironmentVariable("CLAVIS_GREETER_OK_FILE");
    if (!marker.isEmpty()) {
        QSaveFile file(marker);
        if (!file.open(QIODevice::WriteOnly) || file.write("ok\n") != 3 || !file.commit())
            qCritical() << "Cannot write session marker:" << marker << file.errorString();
    }
    sendEvent({{"event", "success"}});
}
} // namespace

int runBackend() {
    const auto path = qEnvironmentVariable("GREETD_SOCK");
    if (path.isEmpty()) {
        sendEvent({{"event", "fatal"}, {"message", "GREETD_SOCK is not set"}});
        return 1;
    }
    sendEvent({{"event", "ready"}, {"defaultUser", defaultUser()},
               {"startupMode", qEnvironmentVariable("CLAVIS_GREETER_STARTUP", "clock")}});
    std::string line;
    while (std::getline(std::cin, line)) {
        const auto bytes = QByteArray::fromStdString(line).trimmed();
        if (bytes.isEmpty()) continue;
        const auto doc = QJsonDocument::fromJson(bytes);
        if (!doc.isObject()) {
            sendEvent({{"event", "fatal"}, {"message", "malformed request from frontend"}});
            continue;
        }
        const auto message = doc.object();
        if (message["cmd"] == "cancel") break;
        if (message["cmd"] != "login") continue;
        try {
            login(path, message);
            break;
        } catch (const Failure &error) {
            sendEvent({{"event", error.event}, {"message", error.message}});
        }
    }
    return 0;
}
