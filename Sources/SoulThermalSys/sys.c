#include "SoulThermalSys.h"

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <dlfcn.h>
#include <errno.h>
#include <libproc.h>
#include <mach/mach.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sysctl.h>
#include <unistd.h>

#define ST_NAME_SLOT 128

static void set_error(char *err, int cap, const char *message) {
  if (!err || cap <= 0) return;
  snprintf(err, (size_t)cap, "%s", message ? message : "unknown error");
}

static int sysctl_string(const char *name, char *out, int cap) {
  size_t len = (size_t)cap;
  if (sysctlbyname(name, out, &len, NULL, 0) != 0) return -1;
  out[cap - 1] = '\0';
  return 0;
}

static int sysctl_u64(const char *name, uint64_t *out) {
  size_t len = sizeof(*out);
  return sysctlbyname(name, out, &len, NULL, 0) == 0 ? 0 : -1;
}

static int sysctl_int(const char *name, int *out) {
  int value = 0;
  size_t len = sizeof(value);
  if (sysctlbyname(name, &value, &len, NULL, 0) != 0) return -1;
  *out = value;
  return 0;
}

int st_machine_info(char *model, int modelCap, char *chip, int chipCap,
                    char *osVersion, int osCap,
                    int *coresTotal, int *coresPerformance, int *coresEfficiency,
                    uint64_t *memBytes, char *err, int errCap) {
  if (!model || !chip || !osVersion) return 1;
  model[0] = chip[0] = osVersion[0] = '\0';
  if (sysctl_string("hw.model", model, modelCap) != 0) {
    set_error(err, errCap, "sysctl hw.model failed");
    return 1;
  }
  if (sysctl_string("machdep.cpu.brand_string", chip, chipCap) != 0) {
    set_error(err, errCap, "sysctl machdep.cpu.brand_string failed");
    return 1;
  }
  if (sysctl_string("kern.osproductversion", osVersion, osCap) != 0) {
    set_error(err, errCap, "sysctl kern.osproductversion failed");
    return 1;
  }
  int perf = 0, eff = 0;
  if (sysctl_int("hw.perflevel0.physicalcpu", &perf) != 0) perf = 0;
  if (sysctl_int("hw.perflevel1.physicalcpu", &eff) != 0) eff = 0;
  if (coresPerformance) *coresPerformance = perf;
  if (coresEfficiency) *coresEfficiency = eff;
  if (coresTotal) *coresTotal = perf + eff;
  if (memBytes) {
    uint64_t mem = 0;
    if (sysctl_u64("hw.memsize", &mem) == 0) *memBytes = mem;
  }
  return 0;
}

int st_cpu_ticks(uint64_t *user, uint64_t *system, uint64_t *idle, uint64_t *nice,
                 char *err, int errCap) {
  host_cpu_load_info_data_t info;
  mach_msg_type_number_t count = HOST_CPU_LOAD_INFO_COUNT;
  kern_return_t kr = host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO,
                                     (host_info_t)&info, &count);
  if (kr != KERN_SUCCESS) {
    char message[128];
    snprintf(message, sizeof(message), "host_statistics failed: %d", (int)kr);
    set_error(err, errCap, message);
    return 1;
  }
  if (user) *user = info.cpu_ticks[CPU_STATE_USER];
  if (system) *system = info.cpu_ticks[CPU_STATE_SYSTEM];
  if (idle) *idle = info.cpu_ticks[CPU_STATE_IDLE];
  if (nice) *nice = info.cpu_ticks[CPU_STATE_NICE];
  return 0;
}

int st_list_pids(int32_t *pids, int max) {
  if (!pids || max <= 0) return 0;
  int bytes = proc_listpids(PROC_ALL_PIDS, 0, pids, max * (int)sizeof(int32_t));
  if (bytes <= 0) return -1;
  return bytes / (int)sizeof(int32_t);
}

int st_process_times(int32_t pid, char *name, int nameCap, uint64_t *cpuTime) {
  if (pid <= 0) return -1;
  struct rusage_info_v4 info;
  if (proc_pid_rusage(pid, RUSAGE_INFO_V4, (rusage_info_t *)&info) != 0) return -1;
  if (cpuTime) *cpuTime = info.ri_user_time + info.ri_system_time;
  if (name && nameCap > 0) {
    char path[PROC_PIDPATHINFO_MAXSIZE];
    name[0] = '\0';
    if (proc_pidpath(pid, path, sizeof(path)) > 0) {
      const char *base = strrchr(path, '/');
      snprintf(name, (size_t)nameCap, "%s", base ? base + 1 : path);
    } else {
      char shortName[2 * MAXCOMLEN + 1];
      if (proc_name(pid, shortName, sizeof(shortName)) > 0) {
        snprintf(name, (size_t)nameCap, "%s", shortName);
      } else {
        snprintf(name, (size_t)nameCap, "pid %d", pid);
      }
    }
  }
  return 0;
}

/* ---------------------------- 私有 IOHID ---------------------------- */

typedef void *STHIDClient;
typedef void *STHIDService;
typedef void *STHIDEvent;

typedef STHIDClient (*STCreateFn)(CFAllocatorRef);
typedef CFArrayRef (*STServicesFn)(STHIDClient);
typedef CFTypeRef (*STPropertyFn)(STHIDService, CFStringRef);
typedef STHIDEvent (*STCopyEventFn)(STHIDService, int32_t, int32_t, int32_t);
typedef double (*STFloatFn)(STHIDEvent, int32_t);

static int hid_loaded = 0;
static STCreateFn hid_create = NULL;
static STServicesFn hid_services = NULL;
static STPropertyFn hid_property = NULL;
static STCopyEventFn hid_copy_event = NULL;
static STFloatFn hid_float = NULL;

static int load_hid(char *err, int errCap) {
  if (hid_loaded) return hid_create && hid_services && hid_property && hid_copy_event && hid_float ? 0 : 1;
  hid_loaded = 1;
  void *handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
  if (!handle) {
    set_error(err, errCap, dlerror());
    return 1;
  }
  hid_create = (STCreateFn)dlsym(handle, "IOHIDEventSystemClientCreate");
  hid_services = (STServicesFn)dlsym(handle, "IOHIDEventSystemClientCopyServices");
  hid_property = (STPropertyFn)dlsym(handle, "IOHIDServiceClientCopyProperty");
  hid_copy_event = (STCopyEventFn)dlsym(handle, "IOHIDServiceClientCopyEvent");
  hid_float = (STFloatFn)dlsym(handle, "IOHIDEventGetFloatValue");
  if (!hid_create || !hid_services || !hid_property || !hid_copy_event || !hid_float) {
    set_error(err, errCap, "IOHIDEventSystemClient symbols unavailable");
    return 1;
  }
  return 0;
}

int st_hid_temperatures(char *names, double *values, int max,
                        int *servicesOut, int *countOut, char *err, int errCap) {
  if (servicesOut) *servicesOut = 0;
  if (countOut) *countOut = 0;
  if (load_hid(err, errCap) != 0) return 1;
  STHIDClient client = hid_create(kCFAllocatorDefault);
  if (!client) {
    set_error(err, errCap, "IOHIDEventSystemClientCreate returned null");
    return 1;
  }
  CFArrayRef list = hid_services(client);
  long total = list ? (long)CFArrayGetCount(list) : 0;
  if (servicesOut) *servicesOut = (int)total;
  int count = 0;
  for (long i = 0; i < total && count < max; i += 1) {
    STHIDService service = (STHIDService)CFArrayGetValueAtIndex(list, i);
    STHIDEvent event = hid_copy_event(service, 15, 0, 0);
    if (!event) continue;
    double celsius = hid_float(event, 15 << 16);
    char name[ST_NAME_SLOT] = "-";
    CFTypeRef product = hid_property(service, CFSTR("Product"));
    if (product && CFGetTypeID(product) == CFStringGetTypeID()) {
      CFStringGetCString((CFStringRef)product, name, sizeof(name), kCFStringEncodingUTF8);
    }
    // CopyProperty 返回 +1；不释放会让常驻 2s 采样持续泄漏 CFString。
    if (product) CFRelease(product);
    if (names && values) {
      memcpy(names + (size_t)count * ST_NAME_SLOT, name, ST_NAME_SLOT);
      names[(size_t)count * ST_NAME_SLOT + ST_NAME_SLOT - 1] = '\0';
      values[count] = celsius;
    }
    count += 1;
    CFRelease(event);
  }
  if (list) CFRelease(list);
  CFRelease(client);
  if (countOut) *countOut = count;
  return 0;
}

/* --------------------------- voltage-states -------------------------- */

static int is_voltage_key(const char *key) {
  const char *prefix = "voltage-states";
  size_t len = strlen(prefix);
  if (strncmp(key, prefix, len) != 0) return 0;
  const char *p = key + len;
  if (*p == '\0') return 0;
  for (; *p; p += 1) {
    if (*p < '0' || *p > '9') return 0;
  }
  return 1;
}

static uint32_t read_u32_le(const uint8_t *bytes) {
  return (uint32_t)bytes[0] | ((uint32_t)bytes[1] << 8) |
         ((uint32_t)bytes[2] << 16) | ((uint32_t)bytes[3] << 24);
}

int st_voltage_tables(char *names, int *pairs, uint32_t *minFirst, uint32_t *maxFirst,
                      int max, int *countOut, char *err, int errCap) {
  if (countOut) *countOut = 0;
  io_registry_entry_t root = IORegistryGetRootEntry(kIOMainPortDefault);
  if (!root) {
    set_error(err, errCap, "IORegistryGetRootEntry failed");
    return 1;
  }
  io_iterator_t iterator = 0;
  kern_return_t kr = IORegistryEntryCreateIterator(root, kIOServicePlane,
                                                   kIORegistryIterateRecursively, &iterator);
  IOObjectRelease(root);
  if (kr != KERN_SUCCESS) {
    set_error(err, errCap, "IORegistryEntryCreateIterator failed");
    return 1;
  }
  int count = 0;
  io_object_t entry;
  while ((entry = IOIteratorNext(iterator))) {
    CFMutableDictionaryRef properties = NULL;
    if (IORegistryEntryCreateCFProperties(entry, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS && properties) {
      CFIndex n = CFDictionaryGetCount(properties);
      if (n > 0 && n < 1024) {
        CFStringRef keys[1024];
        CFTypeRef values[1024];
        CFDictionaryGetKeysAndValues(properties, (const void **)keys, (const void **)values);
        for (CFIndex i = 0; i < n && count < max; i += 1) {
          char key[ST_NAME_SLOT];
          if (!CFStringGetCString(keys[i], key, sizeof(key), kCFStringEncodingUTF8)) continue;
          if (!is_voltage_key(key)) continue;
          CFTypeRef value = values[i];
          if (!value || CFGetTypeID(value) != CFDataGetTypeID()) continue;
          CFDataRef data = (CFDataRef)value;
          CFIndex length = CFDataGetLength(data);
          int tablePairs = (int)(length / 8);
          if (tablePairs <= 0) continue;
          const uint8_t *bytes = CFDataGetBytePtr(data);
          uint32_t low = UINT32_MAX;
          uint32_t high = 0;
          for (int p = 0; p < tablePairs; p += 1) {
            uint32_t first = read_u32_le(bytes + (size_t)p * 8);
            if (first < low) low = first;
            if (first > high) high = first;
          }
          if (names) {
            memcpy(names + (size_t)count * ST_NAME_SLOT, key, ST_NAME_SLOT);
            names[(size_t)count * ST_NAME_SLOT + ST_NAME_SLOT - 1] = '\0';
          }
          if (pairs) pairs[count] = tablePairs;
          if (minFirst) minFirst[count] = low == UINT32_MAX ? 0 : low;
          if (maxFirst) maxFirst[count] = high;
          count += 1;
        }
      }
      CFRelease(properties);
    }
    IOObjectRelease(entry);
  }
  IOObjectRelease(iterator);
  if (count == 0) {
    set_error(err, errCap, "no voltage-states properties found");
    return 1;
  }
  if (countOut) *countOut = count;
  return 0;
}
