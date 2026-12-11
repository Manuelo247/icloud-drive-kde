// Lanzador de la ventana de conexión (conectar.qml, en la misma carpeta que este programa).
// Existe solo para que la ventana lleve el icono de iCloud Drive: el runtime `qml` de Qt pone su
// propio logo a la ventana y KDE lo prefiere al del archivo .desktop.
//   icloud-drive-conectar -- login|codigo <archivo-salida> [correo]
#include <QCoreApplication>
#include <QDir>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QUrl>

int main(int argc, char *argv[])
{
    qputenv("QML_XHR_ALLOW_FILE_WRITE", "1");   // la ventana deja lo tecleado en <archivo-salida>
    QGuiApplication app(argc, argv);
    QGuiApplication::setDesktopFileName(QStringLiteral("icloud-drive-conectar"));
    QGuiApplication::setWindowIcon(QIcon::fromTheme(QStringLiteral("icloud-drive"),
                                                    QIcon::fromTheme(QStringLiteral("folder-cloud"))));

    QQmlApplicationEngine motor;
    QObject::connect(&motor, &QQmlApplicationEngine::exit, &app, &QCoreApplication::exit,
                     Qt::QueuedConnection);
    QObject::connect(&motor, &QQmlApplicationEngine::objectCreationFailed, &app,
                     [] { QCoreApplication::exit(2); }, Qt::QueuedConnection);
    motor.load(QUrl::fromLocalFile(QDir(QCoreApplication::applicationDirPath()).filePath(QStringLiteral("conectar.qml"))));
    return app.exec();
}
