// AudioFlinger and AudioPolicyService in a process of their own (the PC image has no mediaserver: no stagefright yet).
#define LOG_TAG "audioserver"
#include <binder/IPCThreadState.h>
#include <binder/ProcessState.h>
#include <cutils/log.h>
#include "AudioFlinger.h"
#include "AudioPolicyService.h"

using namespace android;

int main() {
    sp<ProcessState> proc(ProcessState::self());
    AudioFlinger::instantiate();
    AudioPolicyService::instantiate();
    ProcessState::self()->startThreadPool();
    IPCThreadState::self()->joinThreadPool();
}
