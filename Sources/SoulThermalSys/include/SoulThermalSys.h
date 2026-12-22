#ifndef SOUL_THERMAL_SYS_H
#define SOUL_THERMAL_SYS_H

#include <stdint.h>
#include <sys/types.h>

// 项目内 C shim：包住 Swift 难以直接表达的 mach / libproc / 私有 IOHID / IOKit 调用。
// 所有函数返回 0 表示成功，非 0 表示失败（错误串写进 err 缓冲），不抛异常、不退出进程。

int st_machine_info(char *model, int modelCap, char *chip, int chipCap,
                    char *osVersion, int osCap,
                    int *coresTotal, int *coresPerformance, int *coresEfficiency,
                    uint64_t *memBytes, char *err, int errCap);

int st_cpu_ticks(uint64_t *user, uint64_t *system, uint64_t *idle, uint64_t *nice,
                 char *err, int errCap);

int st_list_pids(int32_t *pids, int max);

int st_process_times(int32_t pid, char *name, int nameCap, uint64_t *cpuTime);

// names 为 count 个槽位、每槽 128 字节的平铺缓冲；values 与之一一对应。
int st_hid_temperatures(char *names, double *values, int max,
                        int *services, int *count, char *err, int errCap);

int st_voltage_tables(char *names, int *pairs, uint32_t *minFirst, uint32_t *maxFirst,
                      int max, int *count, char *err, int errCap);

#endif
