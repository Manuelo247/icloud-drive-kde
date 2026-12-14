// Clic derecho en Dolphin dentro de ~/iCloud Drive (o sobre la carpeta misma = todo), como el Finder:
//   «Descargar ahora»      -> si algo de lo elegido está solo en iCloud
//   «Mantener descargado»  -> si algo no está marcado para quedarse en el equipo
//   «Eliminar descarga»    -> si algo está bajado o marcado (borra SOLO la copia local)
// Lee el estado de $XDG_RUNTIME_DIR/icloud-drive/estado.json y la lista de marcados.
// El trabajo lo hace icloud_accion.py.

#include <KAbstractFileItemActionPlugin>
#include <KFileItemListProperties>
#include <KPluginFactory>

#include <QAction>
#include <QDir>
#include <QFile>
#include <QIcon>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QStandardPaths>
#include <QUrl>
#include <QWidget>

class ICloudAcciones : public KAbstractFileItemActionPlugin
{
    Q_OBJECT
public:
    explicit ICloudAcciones(QObject *parent, const QVariantList & = {})
        : KAbstractFileItemActionPlugin(parent)
    {
    }

    QList<QAction *> actions(const KFileItemListProperties &props, QWidget *parentWidget) override
    {
        const QString root = QDir::homePath() + QStringLiteral("/iCloud Drive");
        QStringList paths, rels;
        for (const QUrl &u : props.urlList()) {
            const QString p = u.toLocalFile();
            if (!u.isLocalFile())
                return {};
            if (p == root || p == root + QLatin1Char('/'))
                rels << QString();
            else if (p.startsWith(root + QLatin1Char('/')))
                rels << p.mid(root.size() + 1);
            else
                return {};
            paths << p;
        }
        if (paths.isEmpty())
            return {};

        const QJsonObject estados = leerEstados();
        const QStringList marcados = leerMarcados();

        bool algoEnNube = false, algoSinMarcar = false, algoBajado = false;
        for (const QString &rel : std::as_const(rels)) {
            if (rel.isEmpty()) { // iCloud Drive entero
                algoEnNube = algoSinMarcar = algoBajado = true;
                continue;
            }
            const QString st = estados.value(rel).toString();
            if (st != QLatin1String("local"))
                algoEnNube = true; // carpeta «parcial» o archivo sin bajar
            if (!st.isEmpty())
                algoBajado = true;
            bool marcado = false;
            for (const QString &m : marcados)
                if (m.isEmpty() || rel == m || rel.startsWith(m + QLatin1Char('/')))
                    marcado = true;
            if (marcado)
                algoBajado = true;
            else
                algoSinMarcar = true;
        }

        auto make = [&](const QString &icon, const QString &text, const QString &verb) {
            auto *a = new QAction(QIcon::fromTheme(icon), text, parentWidget);
            connect(a, &QAction::triggered, this, [paths, verb]() {
                // instalado por instalar.sh en $XDG_DATA_HOME/icloud-drive (~/.local/share/icloud-drive)
                const QString accion = QStandardPaths::locate(QStandardPaths::GenericDataLocation,
                                                              QStringLiteral("icloud-drive/estado/icloud_accion.py"));
                if (accion.isEmpty())
                    return;
                QStringList args{accion, verb};
                args << paths;
                QProcess::startDetached(QStringLiteral("/usr/bin/python3"), args);
            });
            return a;
        };
        QList<QAction *> out;
        if (algoEnNube)
            out << make(QStringLiteral("icloud-descargar-ahora"), QStringLiteral("Descargar ahora"), QStringLiteral("bajar"));
        if (algoSinMarcar)
            out << make(QStringLiteral("icloud-mantener-descargado"), QStringLiteral("Mantener descargado"), QStringLiteral("mantener"));
        if (algoBajado)
            out << make(QStringLiteral("icloud-eliminar-descarga"), QStringLiteral("Eliminar descarga"), QStringLiteral("liberar"));
        out << make(QStringLiteral("view-refresh"), QStringLiteral("Actualizar desde iCloud"), QStringLiteral("actualizar"));
        return out;
    }

private:
    static QJsonObject leerEstados()
    {
        QFile f(QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/icloud-drive/estado.json"));
        if (!f.open(QIODevice::ReadOnly))
            return {};
        return QJsonDocument::fromJson(f.readAll()).object().value(QStringLiteral("archivos")).toObject();
    }

    static QStringList leerMarcados()
    {
        const QString estado = qEnvironmentVariable("XDG_STATE_HOME", QDir::homePath() + QStringLiteral("/.local/state"));
        QFile f(estado + QStringLiteral("/icloud-drive/mantener.txt"));
        if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
            return {};
        QStringList out;
        while (!f.atEnd()) {
            QString l = QString::fromUtf8(f.readLine());
            if (l.endsWith(QLatin1Char('\n')))
                l.chop(1);
            out << l; // "" = iCloud Drive entero
        }
        return out;
    }
};

K_PLUGIN_CLASS_WITH_JSON(ICloudAcciones, "icloudacciones.json")

#include "icloudacciones.moc"
