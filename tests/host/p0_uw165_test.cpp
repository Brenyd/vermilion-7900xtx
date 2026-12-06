// Host test (b130): the pipe-0 engine's uw60 -> uw165 set with a link retrain against a register model.
// c++ -std=c++17 -I src/vermilion-boot tests/host/p0_uw165_test.cpp -o /tmp/p0t && /tmp/p0t
#include <cstdio>
#include <cstring>
#include <map>
#include "PhxPipe0.h"
#include "PhxDpLink.h"
#include "phx_p0_plan_uw60.inc"
#include "phx_p0_plan_uw100.inc"
#include "phx_p0_plan_uw165.inc"
using namespace phxp0;
static std::map<uint32_t, uint32_t> R;
static uint64_t gNow; static uint32_t gFrame0, gFrame1; static int gRelinkFail, gRelinks; static uint32_t gHz = 60; static int gHbr3;
static uint32_t mrd(void *, uint32_t r) {
    uint32_t v = R[r];
    if (r == kOtg0Control) v = (v & ~kMasterEnState) | ((v & 1) ? kMasterEnState : 0);
    if (r == kStream) v = (v & ~kStreamStatus) | ((v & 1) && (R[kOtg0Control] & 1) && (R[kLinkCntl] & 0x10) ? kStreamStatus : 0);
    if (r == kOtg0Lock) v = (v & ~kLockStatus) | ((v & 1) ? kLockStatus : 0);
    if (r == kDigFifo) v = (v & ~kFifoResetDone) | ((v & 2) ? kFifoResetDone : 0);
    if (r == kHubp0Cntl) v |= kHubpNoReq;
    if (r == kOtg0Frame) v = (R[kOtg0Control] & 1) ? static_cast<uint32_t>(gNow * gHz / 1000000) : gFrame0;
    if (r == kLinkCntl && (v & 0x10)) v |= 0x100;
    if (r == kVidM && !gHbr3) v = static_cast<uint32_t>(0x4bf3ull * R[0x00141] / 319750000ull);   // the hardware measures M (GOP convention, HBR2)
    return v;
}
static void mwr(void *, uint32_t r, uint32_t v) {
    R[r] = v;
    if (r == kOtg0VTotal) gHz = (v & 0x7fff) == 0x6b4 ? 165 : (v & 0x7fff) == 0x5e5 ? 100 : 60;
}
static uint32_t mm(void *, uint64_t) { return 0; }
static void mmw(void *, uint64_t, uint32_t) {}
static void dl(void *, uint32_t us) { gNow += us; }
static uint64_t now(void *) { return gNow; }
static int relink(void *, uint32_t rate, char *why, unsigned n) {
    gRelinks++;
    if (R[kStream] & 1) { snprintf(why, n, "TEST: stream on during the retrain"); return -1; }
    R[kLinkCntl] = 0; R[0x05672] = 0;
    if (gRelinkFail > 0 && rate == 0x1e) { gRelinkFail--; snprintf(why, n, "TEST: training failed"); return -1; }
    R[kLinkCntl] = 0x10; R[kDpConfig] = 3; R[0x05672] = 0x101;
    gHbr3 = rate == 0x1e; R[kVidM] = 0x5089;
    snprintf(why, n, "TEST: trained 0x%x", rate);
    return 0;
}
static const char *ready(void *, uint32_t) { return nullptr; }
static void gop() {
    R.clear(); gHz = 60; gHbr3 = 0;
    for (const phx_s2_step &s : kPhxP0_uw60) R[s.reg] = s.val;
    R[kOtg0Control] = 1; R[kVtg0] |= kVtgEnable; R[kLinkCntl] = 0x10; R[kDpConfig] = 3; R[kStream] = 1; R[kDigFifo] = 0x1d;
    R[0x00141] = 319750000; R[kPixFmt] = 0x02000000; R[0x056CA] = 0x40000000; R[0x056D0] = 0x100; R[0x0012F] = 0xdb6; R[kDentist] = 0x0f7f1010;
    R[kDet0] = 9; R[kArb] = 2; R[kDigFe] = kSymclkFeOn; R[0x05671] = 0x20000200; R[0x05672] = 0x101;
}
int main() {
    static const Plan p60 = {kPhxP0_uw60, sizeof kPhxP0_uw60 / sizeof kPhxP0_uw60[0], kPhxP0_uw60Info};
    static const Plan p100 = {kPhxP0_uw100, sizeof kPhxP0_uw100 / sizeof kPhxP0_uw100[0], kPhxP0_uw100Info};
    static const Plan p165 = {kPhxP0_uw165, sizeof kPhxP0_uw165 / sizeof kPhxP0_uw165[0], kPhxP0_uw165Info, 0x1e};
    static const Plan *const pl[] = {&p60, &p100, &p165};
    int bad = 0;
    const char *w = nullptr;
    for (const Plan *p : pl) if (!staticCheck(*p, &w)) { printf("FAIL staticCheck %s: %s\n", p->info.name, w); bad++; }
    if (!sameTimingConsistent(pl, 3, &w)) { printf("FAIL consistent: %s\n", w); bad++; }
    Env e{}; e.io = {nullptr, mrd, mwr, mm, mmw, dl}; e.enable = 1; e.nowUs = now; e.relink = relink; e.relinkReady = ready;
    auto expect = [&](const char *what, bool ok, const State &st) { printf("%s %s: %s | %s\n", ok ? "ok  " : "FAIL", what, st.why, st.relinkWhy); if (!ok) bad++; };
    {   // 1: GOP 60 -> 165, the retrain passes
        gop(); static State st; st = State{}; MacOut o{};
        const int r = macSet(e, st, pl, 3, p165, 0, &o);
        expect("60->165", r == kDone && gRelinks == 1 && R[kPixFmt] == 0x41000000 && (R[0x0012F] & 7) == 2 && (R[kDigFifo] & 0x17f) == 0x11d &&
               (R[0x056D0] & 0xd00) == 0x500 && R[0x056CA] == 0x20000000 && (R[kOtg0VTotal] & 0x7fff) == 0x6b4 && !st.halted && !st.dark, st);
        const int r2 = macSet(e, st, pl, 3, p165, 0, &o);
        expect("165->165 same", r2 == kSame, st);
        const int r3 = macSet(e, st, pl, 3, p100, 0, &o);
        expect("165->100 refused", r3 == kRefused, st);
    }
    {   // 2: 100 -> 165
        gop(); static State st; st = State{}; MacOut o{}; gRelinks = 0;
        int r = macSet(e, st, pl, 3, p100, 0, &o);
        expect("60->100", r == kDone && gRelinks == 0, st);
        r = macSet(e, st, pl, 3, p165, 0, &o);
        expect("100->165", r == kDone && gRelinks == 1, st);
    }
    {   // 3: the retrain fails: fell back to 60 on HBR2, registers as before
        gop(); static State st; st = State{}; MacOut o{}; gRelinks = 0; gRelinkFail = 1;
        const int r = macSet(e, st, pl, 3, p165, 0, &o);
        expect("60->165 retrain fails -> fell back", r == kFellBack && gRelinks == 2 && R[kPixFmt] == 0x02000000 && (R[0x0012F] & 7) == 6 &&
               (R[kDigFifo] & 0x17f) == 0x1d && (R[0x056D0] & 0xd00) == 0x100 && (R[kOtg0VTotal] & 0x7fff) == 0x5c8 && !st.halted && !st.dark, st);
    }
    {   // 4: no retrain callback: refused, nothing written
        gop(); static State st; st = State{}; MacOut o{}; Env e2 = e; e2.relink = nullptr;
        const std::map<uint32_t, uint32_t> before = R;
        const int r = run(e2, st, pl, 3, p165, kCmdSet);
        expect("no callback refused", r == kRefused && st.writes == 0, st);
    }
    {   // 5: link commands on DP B
        uint32_t c[16]; const char *why = nullptr;
        phxdpl::txCmd(c, phxdpl::kConnB, phxdpl::kTxEnable, 4, phxdpl::symclk10k(phxdpl::kHbr3), 0);
        const bool en = c[0] == 0x3c000180 && c[1] == 0x04000101 && c[2] == 0x00013c68 && c[3] == 0xf4000003 && phxdpl::txAllowed(c, phxdpl::kConnB, &why);
        phxdpl::txCmd(c, phxdpl::kConnB, phxdpl::kTxDisable, 0, 0, 0);
        const bool dis = c[1] == 0x00000001 && c[2] == 0 && c[3] == 0xf4130003 && phxdpl::txAllowed(c, phxdpl::kConnB, &why);
        phxdpl::txCmd(c, phxdpl::kConnB, phxdpl::kTxVsemph, 4, phxdpl::symclk10k(phxdpl::kHbr3), 0x0a);
        const bool vs = c[1] == 0x040a0b01 && c[2] == 0x00013c68 && c[3] == 0xf6130003 && phxdpl::txAllowed(c, phxdpl::kConnB, &why);
        phxdpl::txCmd(c, phxdpl::kConns[0], phxdpl::kTxEnable, 4, phxdpl::symclk10k(phxdpl::kHbr3), 0);
        const bool aRef = !phxdpl::txAllowed(c, phxdpl::kConns[0], &why);
        const phxdpl::Conn fakeB = {"x", 1, 1, 3, 3, 4};
        phxdpl::txCmd(c, fakeB, phxdpl::kTxEnable, 4, phxdpl::symclk10k(phxdpl::kHbr2), 0);
        const bool bRef = !phxdpl::txAllowed(c, fakeB, &why);
        const bool wr = phxdpl::writeAllowed(phxdpl::kConnB, 0x056C8) && phxdpl::writeAllowed(phxdpl::kConnB, 0x056CB) && !phxdpl::writeAllowed(phxdpl::kConnB, 0x058C8) && !phxdpl::writeAllowed(phxdpl::kConnB, 0x05001);
        printf("%s DP B commands = Linux T1 bytes (enable %d disable %d vsemph %d), HBR3 off DP B refused %d, PHY B off kConnB refused %d, writes %d\n",
               en && dis && vs && aRef && bRef && wr ? "ok  " : "FAIL", en, dis, vs, aRef, bRef, wr);
        if (!(en && dis && vs && aRef && bRef && wr)) bad++;
    }
    printf("%s\n", bad ? "FAILED" : "all passed");
    return bad ? 1 : 0;
}
