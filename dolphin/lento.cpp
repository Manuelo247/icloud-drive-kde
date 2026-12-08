#include <KFileItem>
#include <KFileSystemType>
#include <QCoreApplication>
#include <cstdio>
int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    for (int i = 1; i < argc; ++i) {
        const QString p = QString::fromLocal8Bit(argv[i]);
        KFileItem it(QUrl::fromLocalFile(p));
        printf("%s  tipo=%s  lento=%d\n", argv[i], qPrintable(KFileSystemType::fileSystemName(KFileSystemType::fileSystemType(p))), it.isSlow());
    }
}
