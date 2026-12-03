/* Replays pen events into an input device, in real time, for measuring
 * Pawlette against other apps with identical strokes (see README.md).
 * Reads lines "delay_us type code value" from stdin; each is written to the
 * device as a struct input_event after sleeping delay_us. */
#include <fcntl.h>
#include <linux/input.h>
#include <stdio.h>
#include <string.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

int main(int argc, char **argv) {
	if (argc < 2) {
		fprintf(stderr, "usage: penreplay /dev/input/eventN < events.txt\n");
		return 2;
	}
	int fd = open(argv[1], O_WRONLY);
	if (fd < 0) {
		perror("open");
		return 1;
	}
	long delay;
	int type, code, value, n = 0;
	struct timespec next;
	clock_gettime(CLOCK_MONOTONIC, &next);
	while (scanf("%ld %d %d %d", &delay, &type, &code, &value) == 4) {
		next.tv_nsec += delay * 1000;
		while (next.tv_nsec >= 1000000000) {
			next.tv_nsec -= 1000000000;
			next.tv_sec++;
		}
		if (delay > 0)
			clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &next, NULL);
		struct input_event ev;
		memset(&ev, 0, sizeof ev);
		gettimeofday(&ev.time, NULL);
		ev.type = type;
		ev.code = code;
		ev.value = value;
		if (write(fd, &ev, sizeof ev) != sizeof ev) {
			perror("write");
			return 1;
		}
		n++;
	}
	fprintf(stderr, "penreplay: %d events\n", n);
	return 0;
}
