// 丁果 A320《Block Breaker》原版代码标注脚本
//
// 前置: 用 Raw Binary 导入 extracted/code.bin, Language = MIPS:LE:32:default,
//       Base Address = 0x80a00000, 先跑 DingooSetup.java, 再跑 Auto Analyze,
//       最后跑本脚本(可反复跑, 幂等)。
//
// 本脚本只写「已用指令逐条核对过」的符号与注释, 没核实的地址一律不动。
// 依据: docs/code-analysis.md 第 3/3.1/3.2 节。
//@category Dingoo
//@keybinding
//@menupath
//@toolbar

import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.Address;
import ghidra.program.model.address.AddressSet;
import ghidra.program.model.data.DataType;
import ghidra.program.model.data.PointerDataType;
import ghidra.program.model.listing.Data;
import ghidra.program.model.listing.Function;
import ghidra.program.model.symbol.SourceType;

public class Annotate extends GhidraScript {

    private static final long BASE = 0x80A00000L;
    private static final long CODE_END = 0x80A3ED68L;
    private static final long DATA_START = 0x80A379DCL;

    private int nFunc = 0, nLabel = 0, nFail = 0;

    @Override
    public void run() throws Exception {

        // ---------- 0. 数据段修正 ----------
        // 0x80A379DC 被启发式当成 29,580 字节的函数, 实为 vtable + RTTI + 字符串区
        try {
            Function bogus = getFunctionAt(toAddr(DATA_START));
            if (bogus != null) {
                createLabel(toAddr(DATA_START), "data_start_vtables_rtti_strings", true);
                removeFunction(bogus);
                println("removed bogus function @ 0x80A379DC");
            }
        } catch (Exception e) {
            println("!! 清理 0x80A379DC 失败: " + e.getMessage());
        }

        // ---------- 1. 入口与主循环 ----------
        func(0x80A00310L, "app_entry", null);
        func(0x80A003F4L, "getext", null);
        func(0x80A0040CL, "AppMain",
            "最多重试 10 次引擎初始化(0x80A007EC), 失败死循环, 成功 -> app_run(0x80A02210)");
        func(0x80A02210L, "app_run",
            "g_app=hwnd; str_assign(\".\\res\\\"); new(0x1694); DZK_Screen_ctor(s,0);\n" +
            "s->Start(); while(running){ pad=kbd_poll(); 7 个手柄位分别派发 onKeyDown/onKeyUp; s->Frame(); }\n" +
            "s->~DZK_Screen(); return 1;");

        // ---------- 2. DZK_Screen 生命周期 ----------
        func(0x80A03458L, "DZK_Screen_ctor",
            "对象 0x1694 字节. 字段见下方 plate: +0x000 vptr, +0x008 10x16B 音效对象(0x10 步长),\n" +
            "+0x0F8/+0x134/+0x394/+0xA38/+0xA9C/+0xAFC 六个纹理对象, +0x1530 大对象,\n" +
            "+0x163C..+0x1658 输入状态, +0x166C 10 个 u16 常量, +0x1680/+0x1684 两个子对象,\n" +
            "+0x1688 started, +0xD4/+0xD8 当前/目标状态, +0xE0 切换锁, +0xF7C..+0xF98 计时与随机.\n" +
            "memset 出三个 360B 数组(+0xB38/+0xCA0/+0xE08) 与一个 1400B 数组(+0x3D0, 未验证语义).\n" +
            "pak 选择: jal 0x80A0E060, 返回 2 -> 0x00250000(70 文件), 否则 0x00050000(66 文件).");
        func(0x80A04280L, "DZK_Screen_Start",
            "若 !started: 初始化计时与随机种子, started(+0x1688)=1");
        func(0x80A042D0L, "DZK_Screen_vt_dtor", "vtable[0] @0x80A37760");
        func(0x80A04348L, "DZK_Screen_vt_1", "vtable[1] @0x80A37764, 语义未定");

        // ---------- 3. 每帧执行链 ----------
        func(0x80A04D20L, "DZK_Screen_Frame",
            "if(!+0x1688) return 1; if(+0xF80) return 1;\n" +
            "ts = 0x80A149B4(+0x1680); *(u32*)+0x1684 = ts;\n" +
            "+0xAC = time_ms(); d = +0xAC - +0xA8;\n" +
            "if (0 <= d < +0xB8) wait_ms(+0xB8 - d);      // 帧率限制在这里\n" +
            "v = time_ms(); +0xA8 = +0xF7C = v;\n" +
            "Tick(s);                                     // 0x80A04E4C\n" +
            "+0xF98 = +0xF7C - +0xF84; +0xF84 = rand();   // 0x80A0B11C\n" +
            "if (++s->+0xF88 == 0x7FFFFFFE) s->+0xF88 = 0;\n" +
            "vid_present(+0x1680); return 1;");
        func(0x80A04E4CL, "DZK_Screen_Tick",
            "if (+0x04) 音乐对象: 音量/曲目 = clamp(g_idx,0,8) 交给 0x80A0DAAC;\n" +
            "Scene_Update(s, s->+0xBC);\n" +
            "Input_ClearEdges(s);");
        func(0x80A04F04L, "Scene_Update",
            "gfx_fill_rect(g->+0x08, 0x33,0x33,0x33);   // 清屏 51,51,51\n" +
            "Input_UpdateEdges(s);\n" +
            "if (s->+0xE0) return;                     // 切换锁\n" +
            "s->+0xD4 = s->+0xD8;                      // 请求的状态生效\n" +
            "st = s->+0xD4 - 5;\n" +
            "if (st >= 0x5F) return;                   // 只有 5..99 有效\n" +
            "switch (st) -> jumptable_scene_state      // 95 项, 11 个分支, 见第 5 节");

        // ---------- 4. 输入子系统 ----------
        func(0x80A0FF08L, "pad_bit_to_key_id",
            "手柄位 -> 逻辑键号(0..0x13). 已确认: 0x00040000->2, 0x00008000->9,\n" +
            "0x00001000->4, 0x00100000->1, 0x00010000->6, 其余->0. 主循环里另外几位\n" +
            "(0x10000000/0x08000000/0x80000000/0x00200000/0x00000400) 未在此函数出现, 含义待查");
        func(0x80A0A860L, "DZK_Screen_onKeyDown",
            "mask = key_id_to_mask(id); s->+0x163C = id; s->+0x1648 |= mask;");
        func(0x80A0A894L, "DZK_Screen_onKeyUp",
            "mask = key_id_to_mask(id); s->+0x163C = id;\n" +
            "if (s->+0x1648 & mask) { s->+0x1650 = s->+0x1648 & mask; s->+0x1648 &= ~mask; }");
        func(0x80A0A8D8L, "key_id_to_mask",
            "id >= 0x14 -> 0; 否则查 jumptable_key_mask @0x80A3833C (20 项).\n" +
            "掩码表: id 1..4 -> 0x4,0x8,0x1,0x2 ; id 5 -> 0x10 ; id 11..19 -> 0x80..0x8000 ;\n" +
            "id 6,7,8,9,10 -> 0x00100000,0x00020000,0x00040000,0x00080000,0x00010000");
        func(0x80A0A800L, "Input_UpdateEdges",
            "prev = +0x1640;  +0x1644 = +0x1648 & ~prev;  +0x164C = convert(+0x1644);\n" +
            "+0x1658 = prev & ~+0x1648;  +0x1654 = convert(+0x1658);  +0x1640 = +0x1648;\n" +
            "即每帧算出「本帧新按下 / 本帧新抬起」两套位, 游戏逻辑读这两个字段");
        func(0x80A0A9E0L, "Input_ClearEdges",
            "把 +0x1640/+0x1644/+0x164C/+0x1650/+0x1654/+0x1658 全清零, 帧尾调用");
        func(0x80A0A99CL, "input_convert_mask_UNKNOWN",
            "被 Input_UpdateEdges 用来把按下/抬起位图转成另一种表示, 返回值存 +0x164C/+0x1654, 语义待查");

        // ---------- 5. 状态机分发的 10 个场景函数 ----------
        // 状态 5..99 只有 11 个 case 分支, 说明状态号是「场景+参数」的组合, 不是单纯的场景 id
        func(0x80A05428L, "Scene_state99", "blit(+0x2DC,0,0) 后画居中文本(+0x2EC), 宽 0x73 或 0x96");
        func(0x80A0716CL, "Scene_state98", "32 字节, 内容待看");
        func(0x80A0559CL, "Scene_state97", null);
        func(0x80A06CECL, "Scene_state48", null);
        func(0x80A0718CL, "Scene_state17", null);
        func(0x80A07440L, "Scene_state16",
            "692B. blit(+0xAE8) 后把 g+0x00 起 0x30 字节(=3 个 vec4)拷到栈上, 再读 +0xAE4");
        func(0x80A064D0L, "Scene_state15", null);
        func(0x80A056A8L, "Scene_state14",
            "180B. blit(+0x2DC,0,0); 若 +0x1CC==0 在 y=0xB9 居中画文本(+0x2F0,宽 0xF0=240),\n" +
            "若 +0x1CC==1 在 y=0xD8 画. 静态画面, 无动态逻辑");
        func(0x80A050A0L, "Scene_state7", null);
        func(0x80A05B24L, "Scene_state5", null);

        // ---------- 5.5 球/砖块物理 ----------
        // 砖块网格: +0xB38, 12 列 x 30 行 = 360 字节, 1 字节/格, 索引 y*12 + x
        // 网格原点 +0x36C/+0x370, 宽高 +0x374(=12)/+0x378(=30), 格子 19 x 10 像素
        func(0x80A05EC8L, "ball_update",
            "遍历球指针数组 +0xA74 (球数 +0xA98), 逐球: 积分 -> ball_collide -> 掉底判定.\n" +
            "球结构: +0x04/+0x08 位置(8.8 定点), +0x0C 速度(掉底时 negu 取反), +0x14/+0x18 半宽/半高,\n" +
            "+0x20 状态字节, +0x21 掉底标志, +0x24 得分累加, +0x30/+0x34 上一帧位置, +0x38 球模式(3=特殊)");
        func(0x80A07ECCL, "ball_collide",
            "位移 dx/dy = 当前位置 - 上一帧位置; 先 grid_probe_3x3;\n" +
            "命中的话 (obj->+0xFCC 非 0) 把 dx/dy 反复减半并回退、每退一步重新探测, 直到 dx=dy=0;\n" +
            "然后按 4 个道具槽 +0xFD0/+0xFE0(+0xFF0.. 为有效标志) 判定跨格命中,\n" +
            "每命中一次调 brick_hit 并把返回值累加进 ball->+0x24;\n" +
            "末尾 ball_set_speed(ball, dir, 0x1300, 0xA00) 即 (19.0, 10.0), +0x38==3 时跳过");
        func(0x80A07A2CL, "grid_probe_3x3",
            "把球周围 3x3 共 9 格搬进三张平行数组(元素 4 字节):\n" +
            "+0x1030+4*i 砖块类型(越界 -1) / +0x1054+4*i 列号 / +0x1078+4*i 行号.\n" +
            "格坐标由 8.8 定点除以 (19<<8=4864) 和 (10<<8=2560) 得到, 魔数 0x6BCA1AF3 / 0x66666667");
        func(0x80A079B0L, "grid_cell_at",
            "参数 (obj, x, y) -> *(s8*)(+0xB38 + y*12 + x), 越界返回 -1;\n" +
            "先用 +0x36C/+0x370 减原点, 再用 +0x374/+0x378 判范围");
        func(0x80A084B4L, "brick_hit",
            "参数 (obj, cell_x, cell_y, side, ?, ball_mode, 1) -> 得分.\n" +
            "内部还有两层门槛: 上下文 +0xAE4->+0xC4 (计数, blez 决定走向), +0xAE4->+0xC8 (开关字节)");
        func(0x80A2F684L, "ball_integrate", "球位置积分(位置 += 速度)");
        func(0x80A2F830L, "ball_??", "参数 (ball, ctx), 返回非 0 则走掉底/反弹分支, 语义待查");
        func(0x80A2F05CL, "ball_set_speed", "参数 (ball, dir, 0x1300, 0xA00) = 速度 (19.0, 10.0), 单位待确认");
        func(0x80A0C4FCL, "ctx_update", "ball_update 开头对 +0xAE4 上下文调用的更新函数");

        // ---------- 5.6 挡板 ----------
        // 挡板属于游戏上下文 ctx = DZK_Screen+0xAE4:
        //   +0x0C 中心 x (8.8), +0x14 vx (8.8), +0x18 半宽, +0x1C 发射 vy,
        //   +0x10 底线 y=0xF000(240.0), +0x24 得分, +0x28 屏宽 240, +0x30 未发射的球, +0x34 关卡索引
        func(0x80A05C10L, "scene_ingame_step",
            "0x5B24+236 正好等于 0x5C10, 所以这里是函数起点; 0x5D24 处有 j 0x80A05C10 构成主循环.\n" +
            "游戏进行中的输入: held=+0x1648, released=+0x1650.\n" +
            "(held & 0xC) == 0xC -> ctx->+0x14 = 0 (左右同按互相抵消);\n" +
            "held & 0x4 -> paddle_accel(ctx,0); held & 0x8 -> paddle_accel(ctx,1);\n" +
            "都不按 -> ctx->+0x14 = 0 (瞬时归零, 无阻尼);\n" +
            "released & 0x00080000 (键号 9) -> launch_ball(ctx)");
        func(0x80A0C3E8L, "paddle_accel",
            "加速度模型: 起步 ±0x400(=4.0), 之后每帧 ±0x800(=8.0), 夹到 ±(屏宽-6*半宽).\n" +
            "注意松手不减速而是直接清 0, 手感来源就在这里");
        func(0x80A0C4FCL, "ctx_update",
            "每帧: 挡板右边界夹到 0xE900(=233.0=240-7, 故半宽 7/总宽 14);\n" +
            "未发射时 ball->+0x04 = ctx->+0x0C + ball->+0x0C (球贴在挡板上跟手);\n" +
            "ball->+0x08 = ctx->+0x10 - ball->+0x18 + 0x200;\n" +
            "ctx->+0x18 = level->+0xAD8 << 8 (半宽从关卡参数读)");
        func(0x80A0C490L, "launch_ball",
            "vy = ball->+0x1C; vx = (ball->+0x04 - ctx->+0x0C) * ball->+0x1C * 2 / ctx->+0x18;\n" +
            "即水平速度正比于球离挡板中心的偏移, 除以半宽归一化; 之后 ctx->+0x30 = 0");

        // ---------- 6. 引擎/库函数 ----------
        func(0x80A0DD00L, "sound_load_war",
            "读 .war 长度 -> size*2 -> 存 +8 -> new(size*2), 即 1 字节解 2 采样(4bit ADPCM)");
        func(0x80A0DBA8L, "sound_ctor", "写入 0x3E80 = 16000 采样率");
        func(0x80A0D480L, "audio_out_open", "waveout 按 8000Hz / 16bit / mono 打开, 缓冲 1600 / 800 字节");
        func(0x80A0B11CL, "rand_update", "线性同余, 模 0x7FFFFFFE");
        func(0x80A14320L, "time_ms", null);
        func(0x80A1435CL, "wait_ms", "Frame 里用作帧率限制");
        func(0x80A18408L, "gfx_fill_rect", "参数 (ctx, r, g, b), 场景更新开头调 0x33,0x33,0x33 清屏");
        func(0x80A0BFF4L, "gfx_blit_sprite", "参数 (dst, sprite, x, y, 0, 0), 场景绘制的主力");
        func(0x80A2FA30L, "operator_new", null);
        func(0x80A2F9E0L, "operator_delete", null);
        func(0x80A376B0L, "memset", "ctor 里用来清 360B/1400B 数组");
        func(0x80A14844L, "vid_child_ctor", "构造 +0x1680 那个子对象");
        func(0x80A149B4L, "vid_get_tick", "Frame 开头取时间戳, 结果写进 *(u32*)+0x1684");
        func(0x80A149C0L, "vid_present", "Frame 末尾提交/翻转, tail-call 到 0x80A145FC(*(a0))");
        func(0x80A14514L, "VID_impl_vt_0", "vtable @0x80A377A0");
        func(0x80A14558L, "VID_impl_vt_1", "vtable @0x80A377A4");

        // ---------- 7. 数据: vtable / RTTI / 跳转表 ----------
        label(0x80A37760L, "vtable_DZK_Screen",
            "[0] 0x80A042D0  [1] 0x80A04348  [2] typeinfo ptr  [3] RTTI 名字指针.\n" +
            "只有 2 个代码槽, 别按 24 槽展开");
        label(0x80A37770L, "rtti_name_DZK_Screen", "N5Brick10DZK_ScreenE");
        label(0x80A377A0L, "vtable_s2d_VID_impl",
            "[0] 0x80A14514  [1] 0x80A14558");
        label(0x80A377B0L, "rtti_name_s2d_VID_impl", "N3s2d8VID_implE");

        // 场景状态跳转表: 95 项, base + (state-5)*4
        makePtrTable(0x80A38108L, 95, "jumptable_scene_state");
        // 逻辑键 -> 位掩码 跳转表: 20 项
        makePtrTable(0x80A3833CL, 20, "jumptable_key_mask");

        println("---- Annotate 完成: 函数 " + nFunc + ", 标签 " + nLabel + ", 失败 " + nFail);
        println("下一步: 找挡板 (racket) 的控制逻辑, 以及 ball_set_speed 的三个参数含义");
    }

    // ------------------------------------------------------------------

    private void func(long addr, String name, String comment) {
        try {
            Address a = toAddr(addr);
            Function f = getFunctionAt(a);
            if (f == null) {
                if (getInstructionAt(a) == null) {
                    disassemble(a);
                }
                f = createFunction(a, name);
            }
            if (f == null) {
                nFail++;
                println("!! 建函数失败 " + name + " @ 0x" + Long.toHexString(addr));
                return;
            }
            if (!f.getName().equals(name)) {
                f.setName(name, SourceType.USER_DEFINED);
            }
            if (comment != null) {
                setPlateComment(a, comment);
            }
            nFunc++;
        } catch (Exception e) {
            nFail++;
            println("!! " + name + " @ 0x" + Long.toHexString(addr) + " : " + e.getMessage());
        }
    }

    private void label(long addr, String name, String comment) {
        try {
            Address a = toAddr(addr);
            createLabel(a, name, true);
            if (comment != null) {
                setPlateComment(a, comment);
            }
            nLabel++;
        } catch (Exception e) {
            nFail++;
            println("!! label " + name + " @ 0x" + Long.toHexString(addr) + " : " + e.getMessage());
        }
    }

    private void makePtrTable(long addr, int count, String name) {
        try {
            Address a = toAddr(addr);
            createLabel(a, name, true);
            DataType ptr = new PointerDataType();
            int made = 0;
            for (int i = 0; i < count; i++) {
                Address cur = a.add((long) i * 4);
                try {
                    if (getDataAt(cur) == null) {
                        Data d = createData(cur, ptr);
                        if (d != null) {
                            made++;
                        }
                    }
                } catch (Exception ignore) {
                    // 已存在或与指令重叠, 跳过
                }
            }
            println("ptr table " + name + " @ 0x" + Long.toHexString(addr) + " : " + made + "/" + count);
            nLabel++;
        } catch (Exception e) {
            nFail++;
            println("!! ptr table " + name + " : " + e.getMessage());
        }
    }
}