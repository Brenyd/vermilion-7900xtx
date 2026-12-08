// steamportfix.dylib: for games that ship an old libsteam_api.dylib (Steamworks SDK around 1.39) and refuse a
// modified copy of it. That library's CSimpleMachClient destructor deallocates a port right it does not own; on
// macOS 26 a hardened process is killed for it (EXC_GUARD, INVALID_RIGHT on a guarded port) inside SteamAPI_Init.
// Loaded with DYLD_INSERT_LIBRARIES (the game must carry com.apple.security.cs.allow-dyld-environment-variables),
// this interposes mach_port_deallocate and drops the calls that would raise the guard: the bootstrap and task
// ports, and names that hold no send, send-once or dead-name right (a receive-only name is released properly). Everything else goes through.
//   cc -dynamiclib -arch x86_64 -o steamportfix.dylib steamportfix.c
//   Steam > game > Properties > Launch options:  DYLD_INSERT_LIBRARIES=/path/steamportfix.dylib %command%
#include <mach/mach.h>
#include <servers/bootstrap.h>
#include <stdio.h>
#include <stdlib.h>
static kern_return_t fix_dealloc(ipc_space_t task, mach_port_name_t name) {
    int skip = 0;
    if (task == mach_task_self()) {
        mach_port_type_t t = 0;
        if (name == bootstrap_port || name == mach_task_self()) skip = 1;
        else if (mach_port_type(task, name, &t) != KERN_SUCCESS) skip = 2;
        else if (!(t & (MACH_PORT_TYPE_SEND | MACH_PORT_TYPE_SEND_ONCE | MACH_PORT_TYPE_DEAD_NAME))) {
            // a receive right only (the client's reply port): deallocate cannot release it; drop the receive right instead
            if (t & MACH_PORT_TYPE_RECEIVE) mach_port_mod_refs(task, name, MACH_PORT_RIGHT_RECEIVE, -1);
            skip = 3;
        }
    }
    if (skip) {
        if (getenv("STEAMPORTFIX_LOG")) fprintf(stderr, "steamportfix: dropped mach_port_deallocate(%#x), reason %d\n", name, skip);
        return KERN_SUCCESS;
    }
    return mach_port_deallocate(task, name);
}
__attribute__((used, section("__DATA,__interpose"))) static struct { void *a, *b; } ip[] = { { fix_dealloc, mach_port_deallocate } };
