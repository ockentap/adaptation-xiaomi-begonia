
#include <linux/uinput.h>
#include <fcntl.h>
#include <unistd.h>
#include <string.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

static int emit(int fd, int type, int code, int val){ struct input_event ev; memset(&ev,0,sizeof ev); ev.type=type; ev.code=code; ev.value=val; return write(fd,&ev,sizeof ev); }
static void ms(int n){ struct timespec ts={n/1000,(long)(n%1000)*1000000L}; nanosleep(&ts,0); }

int main(int argc, char**argv){
    int dur = argc>1? atoi(argv[1]) : 2;
    int y0  = argc>2? atoi(argv[2]) : 1350;
    int y1  = argc>3? atoi(argv[3]) : 300;
    int x0  = argc>4? atoi(argv[4]) : 540;
    int fd = open("/dev/uinput", O_WRONLY|O_NONBLOCK);
    if (fd < 0) { perror("open uinput"); return 1; }
    ioctl(fd, UI_SET_EVBIT, EV_ABS); ioctl(fd, UI_SET_EVBIT, EV_KEY); ioctl(fd, UI_SET_EVBIT, EV_SYN);
    ioctl(fd, UI_SET_KEYBIT, BTN_TOUCH);
    ioctl(fd, UI_SET_ABSBIT, ABS_X); ioctl(fd, UI_SET_ABSBIT, ABS_Y);
    ioctl(fd, UI_SET_PROPBIT, INPUT_PROP_DIRECT);
    struct uinput_abs_setup ax = {0}; ax.code=ABS_X; ax.absinfo.minimum=0; ax.absinfo.maximum=1079;
    ioctl(fd, UI_ABS_SETUP, &ax);
    struct uinput_abs_setup ay = {0}; ay.code=ABS_Y; ay.absinfo.minimum=0; ay.absinfo.maximum=2339;
    ioctl(fd, UI_ABS_SETUP, &ay);
    struct uinput_setup us; memset(&us,0,sizeof us);
    us.id.bustype=BUS_USB; us.id.vendor=0x1235; us.id.product=0x5679;
    strcpy(us.name, "virt-swipe2");
    ioctl(fd, UI_DEV_SETUP, &us); ioctl(fd, UI_DEV_CREATE);
    ms(800);
    time_t start = time(NULL);
    while (time(NULL) - start < dur) {
        int step = y1 > y0 ? 8 : -8;
        emit(fd, EV_ABS, ABS_X, x0); emit(fd, EV_ABS, ABS_Y, y0);
        emit(fd, EV_KEY, BTN_TOUCH, 1); emit(fd, EV_SYN, SYN_REPORT, 0);
        ms(10);
        for (int y=y0; (step<0? y>=y1 : y<=y1); y+=step) { emit(fd, EV_ABS, ABS_Y, y); emit(fd, EV_SYN, SYN_REPORT, 0); ms(8); }
        emit(fd, EV_KEY, BTN_TOUCH, 0); emit(fd, EV_SYN, SYN_REPORT, 0);
        ms(120);
    }
    ms(800);
    ioctl(fd, UI_DEV_DESTROY); close(fd);
    return 0;
}
