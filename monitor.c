#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <mach/mach.h>
#include <sys/sysctl.h>
#include <sys/file.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <time.h>
#include <stdlib.h>

// MTMR 每三秒调用一次，无常驻服务。用相邻两次 CPU tick 差值计算占用。
typedef struct {
    uint32_t ticks[CPU_STATE_MAX];
    time_t last;
    int mode, count, points[13];
} State;

static int gpu(void) {
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AGXAccelerator"));
    if (!service) return -1;
    CFTypeRef stats = IORegistryEntryCreateCFProperty(service, CFSTR("PerformanceStatistics"), NULL, 0);
    IOObjectRelease(service);
    int result = -1;
    if (stats && CFGetTypeID(stats)==CFDictionaryGetTypeID()) {
        CFNumberRef num = CFDictionaryGetValue(stats, CFSTR("Device Utilization %"));
        if (num && CFGetTypeID(num)==CFNumberGetTypeID())
            CFNumberGetValue(num,kCFNumberIntType,&result);
    }
    if (stats) CFRelease(stats);
    return result;
}
static int metric(const char *key) {
    int v;
    size_t len=sizeof v;
    return sysctlbyname(key,&v,&len,NULL,0)==0 ? v : -1;
}
#include <sys/socket.h>
#include <net/if.h>
#include <net/route.h>
#include <net/if_dl.h>
#include <IOKit/ps/IOPowerSources.h>
#include <IOKit/ps/IOPSKeys.h>

static int number(CFDictionaryRef d,CFStringRef key){
    CFNumberRef x=CFDictionaryGetValue(d,key);
    int n=-1;
    if(x && CFGetTypeID(x)==CFNumberGetTypeID()) CFNumberGetValue(x,kCFNumberIntType,&n);
    return n;
}
static void battery(int cn){
    CFTypeRef data=IOPSCopyPowerSourcesInfo();
    CFArrayRef list=data?IOPSCopyPowerSourcesList(data):NULL;
    int pct=-1,charging=0;
    for(CFIndex i=0;list && i<CFArrayGetCount(list);i++){
        CFDictionaryRef d=IOPSGetPowerSourceDescription(data,CFArrayGetValueAtIndex(list,i));
        if(!d)continue;
        CFTypeRef type=CFDictionaryGetValue(d,CFSTR(kIOPSTypeKey));
        if(!type || !CFEqual(type,CFSTR(kIOPSInternalBatteryType)))continue;
        int now=number(d,CFSTR(kIOPSCurrentCapacityKey)),max=number(d,CFSTR(kIOPSMaxCapacityKey));
        if(max>0 && now>=0)pct=100*now/max;
        charging=CFDictionaryGetValue(d,CFSTR(kIOPSIsChargingKey))==kCFBooleanTrue;
        break;
    }
    if(list) CFRelease(list);
    if(data) CFRelease(data);
    printf("%s%s ",charging?"⚡":"",cn?"电池":"BAT");
    if(pct<0) printf("--"); else printf("%d%%",pct);
}

// Aggregate active physical en* links, excluding utun, loopback and bridges.
typedef struct { uint64_t rx,tx,mask; double at; int upload; } Network;
static int totals(Network *n){
    int mib[]={CTL_NET,PF_ROUTE,0,0,NET_RT_IFLIST2,0};
    size_t size=0;
    if(sysctl(mib,6,NULL,&size,NULL,0))return 0;
    char *buf=malloc(size);
    if(!buf || sysctl(mib,6,buf,&size,NULL,0)){free(buf);return 0;}
    for(char *p=buf; p+sizeof(struct if_msghdr2)<=buf+size;){
        struct if_msghdr2 *h=(struct if_msghdr2 *)p;
        if(!h->ifm_msglen || p+h->ifm_msglen>buf+size)break;
        if(h->ifm_type==RTM_IFINFO2 && (h->ifm_flags&IFF_UP) && (h->ifm_flags&IFF_RUNNING)){
            char name[IF_NAMESIZE];
            if(if_indextoname(h->ifm_index,name) && strncmp(name,"en",2)==0){
                n->rx+=h->ifm_data.ifi_ibytes; n->tx+=h->ifm_data.ifi_obytes;
                n->mask |= 1ULL<<(h->ifm_index%64);
            }
        }
        p+=h->ifm_msglen;
    }
    free(buf);
    n->at=clock_gettime_nsec_np(CLOCK_MONOTONIC)/1e9;
    return n->mask!=0;
}
static void network(int cn,int toggle){
    Network prev={0},cur={0};
    int fd=open(".net-v1",O_RDWR|O_CREAT|O_NOFOLLOW|O_EXLOCK,0600);
    if(fd<0){printf("--");return;}
    if(read(fd,&prev,sizeof prev)!=sizeof prev)prev=(Network){0};
    if(toggle){cur=prev;cur.upload=!prev.upload;}
    else{
        cur.upload=prev.upload;
        int valid=totals(&cur);
        double dt=cur.at-prev.at;
        uint64_t a=cur.upload?cur.tx:cur.rx,b=cur.upload?prev.tx:prev.rx;
        printf("%s%s ",cn?"网速":"NET",cur.upload?"↑":"↓");
        if(!valid || prev.mask!=cur.mask || dt<0.05 || dt>25 || a<b)printf("--");
        else{
            double rate=(a-b)/dt/1000;
            if(rate<1000)printf("%.0fKB/s",rate);
            else if(rate<1000000)printf("%.1fMB/s",rate/1000);
            else printf("%.1fGB/s",rate/1000000);
        }
    }
    pwrite(fd,&cur,sizeof cur,0);
    close(fd);
}

// RAM and gauge are requested by separate MTMR buttons. Share a sample for 600 ms.
typedef struct {uint64_t at,used,total;} Memory;
static int ramUsage(int show){
    uint64_t now=clock_gettime_nsec_np(CLOCK_MONOTONIC);
    Memory sample={0};
    int fd=open(".memory-v1",O_RDWR|O_CREAT|O_NOFOLLOW|O_EXLOCK,0600);
    if(fd<0 || read(fd,&sample,sizeof sample)!=sizeof sample ||
       !sample.total || sample.used>sample.total || now-sample.at>600000000ULL){
        vm_statistics64_data_t v;
        mach_msg_type_number_t n=HOST_VM_INFO64_COUNT;
        size_t len=sizeof sample.total;
        if(sysctlbyname("hw.memsize",&sample.total,&len,NULL,0) || !sample.total ||
           host_statistics64(mach_host_self(),HOST_VM_INFO64,(host_info64_t)&v,&n)!=KERN_SUCCESS){
            if(fd>=0)close(fd);
            if(show)printf("RAM --");
            return -1;
        }
        sample.at=now;
        sample.used=((uint64_t)v.active_count+v.wire_count+v.compressor_page_count)*vm_page_size;
        if(fd>=0)pwrite(fd,&sample,sizeof sample,0);
    }
    if(fd>=0)close(fd);
    int percent=(int)(100.0*sample.used/sample.total);
    if(show)printf("RAM %.1fG %d%%",sample.used/1073741824.0,percent);
    return percent;
}

int main(int argc, char **argv) {
    if(argc>=2 && !strcmp(argv[1],"ram")){ramUsage(1);return 0;}
    int cn=argc>=5 && !strcmp(argv[4],"zh");
    int trend=argc>=6 && !strcmp(argv[5],"trend");
    if(argc>=2 && !strcmp(argv[1],"battery")){battery(cn);return 0;}
    if(argc>=2 && (!strcmp(argv[1],"net") || !strcmp(argv[1],"flip"))){network(cn,!strcmp(argv[1],"flip"));return 0;}

    int count=argc>=3 ? atoi(argv[2]):9;
    if(count<5 || count>13) count=9;
    int initial=argc>=4 ? atoi(argv[3]):0;
    if(initial<0 || initial>2) initial=0;
    int next=argc>=2 && !strcmp(argv[1],"next");
    int fd=open(".monitor-v2",O_RDWR|O_CREAT|O_NOFOLLOW|O_EXLOCK,0600);
    if(fd<0){if(!next) printf("—");return 0;}
    State s={0};
    if(read(fd,&s,sizeof s)!=sizeof s || s.mode<0 || s.mode>2 || s.count<0 || s.count>count)
        s=(State){.mode=initial};
    if(next){
        s.mode=(s.mode+1)%3;
        s.count=0;
    }else{
        time_t now=time(NULL);
        if(now-s.last>16 || now<s.last){s.count=0;s.last=0;}
        host_cpu_load_info_data_t info;
        mach_msg_type_number_t n=HOST_CPU_LOAD_INFO_COUNT;
        int cpu=-1;
        if(host_statistics(mach_host_self(),HOST_CPU_LOAD_INFO,(host_info_t)&info,&n)==KERN_SUCCESS){
            uint64_t total=0,idle=0;
            for(int i=0;i<CPU_STATE_MAX;i++){
                uint32_t delta=info.cpu_ticks[i]-s.ticks[i];
                total+=delta;
                if(i==CPU_STATE_IDLE) idle=delta;
                s.ticks[i]=info.cpu_ticks[i];
            }
            if(s.last && total) cpu=(int)(((total-idle)*100+total/2)/total);
            s.last=now;
        }else s.last=0;
        int value=-1;
        const char *tag,*tone="gray";
        if(s.mode==0){
            int pressure=metric("kern.memorystatus_vm_pressure_level");
            value=ramUsage(0);
            tone=pressure==1?"mint":pressure==2?"gold":pressure==4?"red":"gray";
            if(trend)printf("%s",pressure==1?"🟢":pressure==2?"🟡":pressure==4?"🔴":"⚪");
            tag=cn?"内存":"RAM";
        }else if(s.mode==1){tone="blue";tag=cn?"处理器":"CPU";value=cpu;}
        else {tone="violet";tag=cn?"图形":"GPU";value=gpu();}
        printf("%s ",tag);
        if(!trend){
            if(value<0 || value>100) printf("--\n%s0",tone);
            else printf("%d%%\n%s%d",value,tone,(value+1)/2);
        }else if(value<0 || value>100) printf("--");
        else{
            const char *bars[]={"▁","▂","▃","▄","▅","▆","▇","█"};
            if(s.count==count){memmove(s.points,s.points+1,(count-1)*sizeof(int));s.count--;}
            s.points[s.count++]=value;
            for(int i=s.count;i<count;i++) printf("·");
            for(int i=0;i<s.count;i++){
                unsigned p=s.points[i];
                printf("%s",bars[p<=100?(p*7+50)/100:0]);
            }
            printf(" %d%%",value);
        }
    }
    int ok=pwrite(fd,&s,sizeof s,0)==sizeof s;
    close(fd);
    return next&&!ok;
}
