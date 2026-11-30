// Must spawn the command as a child instead of exec'ing it: macOS privacy
// checks (TCC) then attribute the child to this binary, whose grant stays
// valid as long as this binary is not rebuilt or moved.
#include <spawn.h>
#include <sys/wait.h>

extern char **environ;

int main(int argc, char *argv[]) {
	if (argc < 2) return 64;
	pid_t pid;
	int status;
	if (posix_spawn(&pid, argv[1], NULL, NULL, &argv[1], environ) != 0) return 127;
	if (waitpid(pid, &status, 0) == -1) return 1;
	return WIFEXITED(status) ? WEXITSTATUS(status) : 1;
}
