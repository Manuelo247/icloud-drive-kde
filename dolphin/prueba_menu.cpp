// Busca los complementos de clic derecho con el MISMO filtro que KFileItemActions (KIO).
#include <KPluginMetaData>
#include <QCoreApplication>
#include <QMimeDatabase>
#include <cstdio>
int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    const QMimeDatabase db;
    for (const char *mt : {"application/pdf", "application/octet-stream", "inode/directory", "image/png"}) {
        const QString common = QString::fromLatin1(mt);
        const auto plugins = KPluginMetaData::findPlugins(QStringLiteral("kf6/kfileitemaction"), [&](const KPluginMetaData &md) {
            const auto mime = db.mimeTypeForName(common);
            const auto list = md.mimeTypes();
            return std::any_of(list.begin(), list.end(), [&](const QString &s) { return mime.inherits(s); });
        });
        bool hay = false;
        for (const auto &md : plugins) hay |= md.pluginId() == QLatin1String("icloudacciones");
        printf("%-26s -> %s\n", mt, hay ? "aparece el menú de iCloud" : "NO aparece");
    }
}
