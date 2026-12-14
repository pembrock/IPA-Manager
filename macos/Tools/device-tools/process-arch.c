#include <libproc.h>
#include <mach/machine.h>
#include <spawn.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
extern char **environ;
int main(int argc, char **argv) {
    if (argc < 2) return 2;
    pid_t pid = atoi(argv[1]);
    int launched = argc > 2;
    if (launched) {
        posix_spawnattr_t attrs;
        posix_spawnattr_init(&attrs);
        posix_spawnattr_setflags(&attrs, POSIX_SPAWN_START_SUSPENDED);
        int rc = posix_spawn(&pid, argv[2], NULL, &attrs, argv + 2, environ);
        posix_spawnattr_destroy(&attrs);
        if (rc) { fprintf(stderr, "posix_spawn=%d\n", rc); return 2; }
    }
    struct proc_archinfo arch = {0};
    int ok = proc_pidinfo(pid, PROC_PIDARCHINFO, 0, &arch, sizeof(arch)) == sizeof(arch);
    printf("process_arch=%s\n", !ok ? "unknown" :
           arch.p_cputype == CPU_TYPE_ARM64 ? "arm64" :
           arch.p_cputype == CPU_TYPE_X86_64 ? "x86_64" : "other");
    fflush(stdout);
    if (launched) {
        int status;
        kill(pid, SIGCONT);
        waitpid(pid, &status, 0);
        if (!WIFEXITED(status)) return 2;
        printf("exit=%d\n", WEXITSTATUS(status));
    }
    return !ok;
}
