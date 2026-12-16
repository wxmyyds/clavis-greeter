// SPDX-License-Identifier: GPL-3.0-only
#include "backend/backend.h"
#include <QDir>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QImageReader>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkInterface>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QTimer>

namespace {
QString readValue(const QString &path) {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) return {};
    return QString::fromLatin1(file.readLine().trimmed());
}

QString loadFont(const QString &name) {
    const auto path = ":/assets/" + name + ".ttf";
    const int id = QFontDatabase::addApplicationFont(path);
    const auto families = QFontDatabase::applicationFontFamilies(id);
    if (families.isEmpty()) {
        qCritical() << "Missing or invalid embedded font:" << path;
        return {};
    }
    return families.first();
}

QUrl optionalImage(const QString &name) {
    const auto path = QCoreApplication::applicationDirPath() + "/images/" + name;
    QImageReader reader(path);
    if (!reader.canRead()) {
        qWarning() << "Using built-in fallback for" << path << reader.errorString();
        return {};
    }
    return QUrl::fromLocalFile(path);
}
}

class Greeter final : public QObject {
    Q_OBJECT
    QProcess backend;
    bool acceptedSession = false;

    void consume() {
        while (backend.canReadLine()) {
            const auto event = QJsonDocument::fromJson(backend.readLine()).object();
            const auto type = event["event"].toString();
            if (type == "ready") {
                emit ready(event["defaultUser"].toString(), event["startupMode"] == "auth");
            } else if (type == "success") {
                acceptedSession = true;
                emit accepted();
            } else if (type == "auth_error" || type == "fatal") {
                qWarning() << "greetd:" << type << event["message"].toString();
                emit failed();
            } else if (type != "prompt") {
                qCritical() << "Invalid backend event";
                QCoreApplication::exit(1);
            }
        }
    }
public:
    void start() {
        backend.setProcessChannelMode(QProcess::ForwardedErrorChannel);
        connect(&backend, &QProcess::readyReadStandardOutput, this, &Greeter::consume);
        connect(&backend, &QProcess::errorOccurred, this, [this] {
            qCritical() << "Backend error:" << backend.errorString();
            QCoreApplication::exit(1);
        });
        connect(&backend, &QProcess::finished, this, [this] {
            consume();
            if (!acceptedSession) {
                qCritical() << "Backend exited before login";
                QCoreApplication::exit(1);
            }
        });
        backend.start(QCoreApplication::applicationFilePath(), {"--backend"});
    }
    Q_INVOKABLE void login(const QString &user, const QString &password) {
        const QJsonObject message{{"cmd", "login"}, {"username", user}, {"password", password}};
        if (backend.write(QJsonDocument(message).toJson(QJsonDocument::Compact) + '\n') < 0) {
            qCritical() << "Backend unavailable:" << backend.errorString();
            QCoreApplication::exit(1);
        }
    }
    Q_INVOKABLE QVariantMap status() const {
        bool wired = false, wifi = false;
        for (const auto &iface : QNetworkInterface::allInterfaces()) {
            if (!iface.flags().testFlag(QNetworkInterface::IsRunning)) continue;
            wired |= iface.type() == QNetworkInterface::Ethernet;
            wifi |= iface.type() == QNetworkInterface::Wifi;
        }
        QVariantMap state{{"wired", wired}, {"wifi", wifi}};
        const QDir power("/sys/class/power_supply");
        for (const auto &name : power.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            const auto path = power.filePath(name);
            if (readValue(path + "/type") != "Battery") continue;
            bool ok;
            int charge = readValue(path + "/capacity").toInt(&ok);
            if (!ok) continue;
            state["charge"] = qBound(0, charge, 100);
            state["charging"] = readValue(path + "/status") == "Charging";
            break;
        }
        const QDir leds("/sys/class/leds");
        for (const auto &name : leds.entryList({"*::capslock", "*::numlock"}, QDir::Dirs)) {
            const auto value = readValue(leds.filePath(name) + "/brightness");
            if (value.isEmpty()) continue;
            const QString key = name.endsWith("capslock") ? "caps" : "num";
            state[key] = state.value(key).toBool() || value.toInt() > 0;
        }
        return state;
    }
signals:
    void ready(QString user, bool auth);
    void accepted();
    void failed();
};

// Check rendered pixels, not just successful QML parsing. Never capture live logins.
static bool checkFrame(QQuickWindow *window, const QString &output) {
    const auto frame = window->grabWindow();
    int bright = 0, dark = 0;
    for (int y = frame.height()/4; y < frame.height()*3/4; y += 4) {
        for (int x = frame.width()/4; x < frame.width()*3/4; x += 4) {
            const int gray = qGray(frame.pixel(x, y));
            bright += gray > 180;
            dark += gray < 170;
        }
    }
    if (bright < 50 || dark < 50 || (!output.isEmpty() && !frame.save(output))) {
        qCritical() << "Missing visible greeter content or cannot save preview:" << frame.size() << output;
        return false;
    }
    qInfo() << "Rendered greeter frame:" << frame.size() << QGuiApplication::platformName();
    return true;
}

int main(int argc, char **argv) {
    if (argc == 2 && QByteArray(argv[1]) == "--backend") {
        QCoreApplication app(argc, argv);
        return runBackend();
    }
    qputenv("QT_FORCE_STDERR_LOGGING", "1");
    // Deterministic, grab-safe rendering for self checks, decided before the
    // platform plugin is loaded (a nested Wayland window cannot be grabbed).
    const bool check = argc > 1 && QByteArray(argv[1]) == "--check";
    const bool preview = check || (argc > 1 && QByteArray(argv[1]) == "--preview");
    if (check) {
        qputenv("QT_QPA_PLATFORM", "offscreen");
        qputenv("QT_QUICK_BACKEND", "software");
    }
    QGuiApplication app(argc, argv);
    const auto args = app.arguments();
    if (args.size() > (check ? 3 : preview ? 2 : 1)) {
        qCritical() << "Usage: clavis-greeter [--backend | --preview | --check [frame.png]]";
        return 2;
    }
    if (!preview && qEnvironmentVariableIsEmpty("GREETD_SOCK")) {
        qCritical() << "Missing GREETD_SOCK: run from greetd or use --preview";
        return 1;
    }
    const auto ui = loadFont("AdwaitaSans-Regular");
    const auto mono = loadFont("AdwaitaMono-Regular");
    const auto symbols = loadFont("Symbols");
    if (ui.isEmpty() || mono.isEmpty() || symbols.isEmpty()) return 1;
    for (const auto *file : {"DefaultLock", "DefaultLockContent", "DefaultLockStatus", "InlineBusyIndicator", "BrailleSpinner"}) {
        const auto path = QString(":/ui/%1.qml").arg(file);
        if (!QFile::exists(path)) {
            qCritical() << "Missing embedded component:" << path;
            return 1;
        }
    }
    Greeter greeter;
    QQmlApplicationEngine engine;
    auto *context = engine.rootContext();
    context->setContextProperty("greeter", &greeter);
    context->setContextProperty("uiFont", ui);
    context->setContextProperty("clockFont", mono);
    context->setContextProperty("iconFont", symbols);
    context->setContextProperty("avatarSource", optionalImage("avatar"));
    context->setContextProperty("wallpaperSource", optionalImage("wallpaper"));
    context->setContextProperty("previewMode", preview);
    context->setContextProperty("startAtAuth", qEnvironmentVariable("CLAVIS_GREETER_STARTUP") == "auth");
    context->setContextProperty("useTwelveHour", qEnvironmentVariable("CLAVIS_GREETER_CLOCK") != "24");
    context->setContextProperty("targetUser", qEnvironmentVariable("CLAVIS_GREETER_USER", preview ? "Guest" : ""));
    engine.load(QUrl("qrc:/ui/DefaultLock.qml"));
    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().value(0));
    if (!window || !window->findChild<QObject *>("passwordField")) {
        qCritical() << "Cannot initialize embedded login window or password field";
        return 1;
    }
    if (check) {
        // Grab after real frames. Software offscreen rendering can hand back an
        // empty buffer at any single moment, so retry a few times.
        auto frames = std::make_shared<int>(0);
        auto timer = new QTimer(&app);
        timer->setInterval(150);
        QObject::connect(timer, &QTimer::timeout, &app, [&app, window, frames, timer, &args] {
            if (*frames < 2) return;
            window->requestUpdate();
            if (++*frames > 40) {
                qCritical() << "No visible greeter content after repeated frames";
                app.exit(1);
            } else if (checkFrame(window, args.value(2))) {
                timer->stop();
                app.exit(0);
            }
        });
        QObject::connect(window, &QQuickWindow::frameSwapped, &app, [frames] { ++*frames; });
        timer->start();
    } else if (!preview) {
        const auto config = qEnvironmentVariable("CLAVIS_GREETER_CONFIG");
        if (!config.isEmpty() && !QFile::exists(config))
            qWarning() << "Login compositor config missing:" << config;
        const auto readyPath = qEnvironmentVariable("CLAVIS_GREETER_READY_FILE");
        if (!readyPath.isEmpty()) {
            QObject::connect(window, &QQuickWindow::frameSwapped, &app, [readyPath] {
                QFile marker(readyPath);
                if (!marker.open(QIODevice::WriteOnly)) {
                    qCritical() << "Cannot signal first frame:" << marker.errorString();
                    QCoreApplication::exit(1);
                }
            }, Qt::SingleShotConnection);
        }
        QTimer::singleShot(0, &greeter, &Greeter::start);
    }
    return app.exec();
}

#include "main.moc"
