// Carga los complementos de emblemas COMO DOLPHIN: QPluginLoader + qobject_cast.
#include <KOverlayIconPlugin>
#include <KPluginMetaData>
#include <QCoreApplication>
#include <QPluginLoader>
#include <QUrl>
#include <cstdio>
int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    const auto plugins = KPluginMetaData::findPlugins(QStringLiteral("kf6/overlayicon"), {}, KPluginMetaData::AllowEmptyMetaData);
    for (const auto &md : plugins) {
        QPluginLoader loader(md.fileName());
        auto *p = qobject_cast<KOverlayIconPlugin *>(loader.instance());
        printf("%s -> %s\n", qPrintable(md.fileName()), p ? "CARGA" : qPrintable(QStringLiteral("NO CARGA: ") + loader.errorString()));
        if (!p) continue;
        for (int i = 1; i < argc; ++i)
            printf("  %s  %s\n", qPrintable(p->getOverlays(QUrl::fromLocalFile(QString::fromLocal8Bit(argv[i]))).join(",")), argv[i]);
    }
}
