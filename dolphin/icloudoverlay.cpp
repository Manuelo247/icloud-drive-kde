// Emblemas de iCloud Drive en Dolphin.
// Lee $XDG_RUNTIME_DIR/icloud-drive/estado.json (lo escribe icloud_estado.py) y responde desde
// memoria: nunca toca la red ni el montaje, así Dolphin no se traba.
// Como en la Mac: lo bajado no lleva icono; solo se marca lo que está en la nube o se sube.
//   sin entrada  -> solo en la nube      -> emblem-icloud-nube
//   "parcial"    -> en la nube (trozos)  -> emblem-icloud-nube
//   "local"      -> en este equipo       -> (nada)
//   "subiendo"   -> subiendo a iCloud    -> emblem-icloud-subiendo
// Dolphin (26.08) reparte la lista en: abajo-der, arriba-izq, arriba-der, y descarta el resto
// (src/views/dolphinfileitemlistwidget.cpp). Dos huecos vacíos delante = arriba a la derecha.

#include <KOverlayIconPlugin>


#include <QDir>
#include <QFile>
#include <QFileSystemWatcher>
#include <QHash>
#include <QJsonDocument>
#include <QJsonObject>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>

class ICloudOverlay : public KOverlayIconPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID "org.kde.overlayicon.icloud" FILE "icloudoverlay.json")
public:
    explicit ICloudOverlay(QObject *parent = nullptr)
        : KOverlayIconPlugin(parent)
    {
        const QString runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
        m_dir = runtime + QStringLiteral("/icloud-drive");
        m_file = m_dir + QStringLiteral("/estado.json");
        m_root = QDir::homePath() + QStringLiteral("/iCloud Drive");

        connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, &ICloudOverlay::scheduleReload);
        connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &ICloudOverlay::scheduleReload);
        m_debounce.setSingleShot(true);
        m_debounce.setInterval(150);
        connect(&m_debounce, &QTimer::timeout, this, &ICloudOverlay::reload);
        // por si el programa de estado arranca después que Dolphin
        m_retry.setInterval(5000);
        connect(&m_retry, &QTimer::timeout, this, &ICloudOverlay::reload);
        reload();
    }

    QStringList getOverlays(const QUrl &url) override
    {
        if (!url.isLocalFile() || !m_ok)
            return {};
        const QString path = url.toLocalFile();
        if (path == m_root || !path.startsWith(m_root + QLatin1Char('/')))
            return {};
        const QString rel = path.mid(m_root.size() + 1);
        return emblemFor(m_states.value(rel));
    }

private:
    static QStringList emblemFor(const QString &state)
    {
        if (state == QLatin1String("local"))
            return {};
        const QString icon = state == QLatin1String("subiendo") ? QStringLiteral("emblem-icloud-subiendo")
                                                                : QStringLiteral("emblem-icloud-nube");
        return {QString(), QString(), icon};
    }

    void scheduleReload() { m_debounce.start(); }

    void reload()
    {
        // vigilar la carpeta (el archivo se reemplaza entero, el vigilante lo pierde)
        if (QDir(m_dir).exists() && !m_watcher.directories().contains(m_dir))
            m_watcher.addPath(m_dir);

        QFile f(m_file);
        QHash<QString, QString> fresh;
        bool ok = false;
        if (f.open(QIODevice::ReadOnly)) {
            const QJsonObject obj = QJsonDocument::fromJson(f.readAll()).object();
            if (obj.value(QStringLiteral("version")).toInt() == 1 && obj.value(QStringLiteral("raiz")).toString() == m_root
                && !obj.value(QStringLiteral("sin_montaje")).toBool()) {
                const QJsonObject files = obj.value(QStringLiteral("archivos")).toObject();
                for (auto it = files.begin(); it != files.end(); ++it)
                    fresh.insert(it.key(), it.value().toString());
                ok = true;
            }
        }
        if (ok) m_retry.stop(); else m_retry.start();

        // avisar a Dolphin solo de lo que cambió
        const bool wasOk = m_ok;
        QSet<QString> changed;
        for (auto it = fresh.cbegin(); it != fresh.cend(); ++it)
            if (m_states.value(it.key()) != it.value())
                changed.insert(it.key());
        for (auto it = m_states.cbegin(); it != m_states.cend(); ++it)
            if (!fresh.contains(it.key()))
                changed.insert(it.key());
        m_states = fresh;
        m_ok = ok;
        if (!wasOk && !ok)
            return;
        for (const QString &rel : std::as_const(changed)) {
            const QUrl u = QUrl::fromLocalFile(m_root + QLatin1Char('/') + rel);
            Q_EMIT overlaysChanged(u, ok ? emblemFor(m_states.value(rel)) : QStringList());
        }
    }

    QString m_dir, m_file, m_root;
    QHash<QString, QString> m_states;
    bool m_ok = false;
    QFileSystemWatcher m_watcher;
    QTimer m_debounce, m_retry;
};



#include "icloudoverlay.moc"
