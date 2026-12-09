/* Private Wine entry: resolve the paired CPU loader relative to this file. */
#include <mach-o/dyld.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>

static int match_optin_list(const char *name, const char *list) {
    if (!name || !*name || !list || !*list) return 0;
    size_t nlen = strlen(name);
    const char *p = list;
    while (*p) {
        while (*p == ':' || *p == ',' || *p == ' ' || *p == '\t') p++;
        if (!*p) break;
        const char *start = p;
        while (*p && *p != ':' && *p != ',') p++;
        const char *end = p;
        while (end > start && (end[-1] == ' ' || end[-1] == '\t')) end--;
        size_t len = (size_t)(end - start);
        if (len == nlen && !strncasecmp(name, start, len)) return 1;
    }
    return 0;
}

int main(int argc, char **argv) {
    char own[PATH_MAX], resolved[PATH_MAX], loader[PATH_MAX], wine[PATH_MAX];
    uint32_t size = sizeof(own);
    if (_NSGetExecutablePath(own, &size) || !realpath(own, resolved)) {
        perror("ARC CPU loader: executable path"); return 2;
    }
    // CrossOver starts children through temporary hard links named for the PE.
    // Carry the original directory, but accept it only for the same shim inode.
    const char *inherited = getenv("ARC_NT_WINE_DIR");
    char candidate[PATH_MAX];
    struct stat actual, paired;
    int useInherited = 0;
    if (inherited) {
        int n = snprintf(candidate, sizeof(candidate), "%s/wine", inherited);
        useInherited = n > 0 && n < (int)sizeof(candidate) &&
            !stat(resolved, &actual) && !stat(candidate, &paired) &&
            actual.st_dev == paired.st_dev && actual.st_ino == paired.st_ino;
    }
    if (useInherited) {
        if (strlen(inherited) >= sizeof(resolved)) return 2;
        strcpy(resolved, inherited);
    } else {
        char *slash = strrchr(resolved, '/');
        if (!slash) return 2;
        *slash = 0;
    }
    if (setenv("ARC_NT_WINE_DIR", resolved, 1)) return 2;
    int a = snprintf(loader, sizeof(loader), "%s/../../arc-nt/runtime_loader", resolved);
    int b = snprintf(wine, sizeof(wine), "%s/wine-nt-original", resolved);
    if (a < 0 || a >= (int)sizeof(loader) || b < 0 || b >= (int)sizeof(wine)) return 2;
    if (access(wine, X_OK)) {
        fprintf(stderr,"ARC CPU loader: paired runtime missing (self=%s wine=%s)\n", own, wine); return 2;
    }
    const char *extra_exes = getenv("BRIDGE_OPTIN_EXES");
    int opted = 0;
    for (int i = 1; i < argc; ++i) {
        const char *name = argv[i];
        for (const char *c = name; *c; ++c) if (*c == '/' || *c == '\\') name = c + 1;
        if ((!strcasecmp(name, "Discovery.exe") || !strcasecmp(name, "Discovery-d.exe") || !strcasecmp(name, "Discovery-e.exe")) ||
            !strcasecmp(name, "runtime_probe.exe") ||
            match_optin_list(name, extra_exes)) opted = 1;
    }
    const char *use_aot = getenv("ARC_NT_USE_AOT");
    const char *use_syscall = getenv("ARC_WINE_SYSCALL_DISPATCH");
    int cpu_loader_enabled = 1;
    if ((use_aot && !strcmp(use_aot, "0")) &&
        (!use_syscall || !strcmp(use_syscall, "0"))) {
        cpu_loader_enabled = 0;
    }
    if (!opted || !cpu_loader_enabled) {
        unsetenv("ARC_NT_CPU_FIX");
        argv[0] = wine;
        execv(wine, argv);
        perror("BridgeBoost stock CPU path"); return 2;
    }
    if (access(loader, X_OK)) {
        fprintf(stderr,"ARC CPU loader: paired runtime missing (self=%s loader=%s wine=%s)\n", own, loader, wine); return 2;
    }
    const char *dyld = getenv("DYLD_INSERT_LIBRARIES");
    if (dyld && *dyld && setenv("ARC_NT_LAB_TARGET_DYLD", dyld, 1)) return 2;
    if (unsetenv("DYLD_INSERT_LIBRARIES") || setenv("ARC_NT_CPU_FIX", "1", 1)) return 2;
    char **next = calloc((size_t)argc + 2, sizeof(*next));
    if (!next) return 2;
    next[0] = loader; next[1] = wine;
    for (int i = 1; i < argc; i++) next[i+1] = argv[i];
    execv(loader, next);
    perror("ARC CPU loader"); return 2;
}
