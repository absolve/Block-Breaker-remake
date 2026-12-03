// 丁果 A320 原生程序 (MIPS32 LE, base 0x80A00000) 导入后的初始化脚本
// 用法: 先把 extracted/code.bin 以 Raw Binary 导入 Ghidra,
//       Language 选 MIPS:LE:32:default, Base Address 填 0x80a00000,
//       然后在 Script Manager 里运行本脚本, 最后跑一次 Auto Analyze。
//@category Dingoo
//@keybinding
//@menupath
//@toolbar

import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.Address;
import ghidra.program.model.address.AddressSet;
import ghidra.program.model.listing.Function;
import ghidra.program.model.symbol.SourceType;

public class DingooSetup extends GhidraScript {

    private static final long BASE = 0x80A00000L;
    private static final long CODE_SIZE = 0x3ED68L;

    @Override
    public void run() throws Exception {
        long[] entries = {0x80A00310L, 0x80A003F4L, 0x80A0040CL};
        String[] names = {"app_entry", "getext", "AppMain"};

        for (int i = 0; i < entries.length; i++) {
            Address a = toAddr(entries[i]);
            Function f = getFunctionAt(a);
            if (f == null) {
                disassemble(a);
                f = createFunction(a, names[i]);
            }
            if (f != null) {
                f.setName(names[i], SourceType.USER_DEFINED);
                println("function " + names[i] + " @ " + a);
            }
        }

        // 全段反汇编, 让 Auto Analyze 能顺着 jal / 跳转表自己长函数
        Address start = toAddr(BASE);
        Address end = toAddr(BASE + CODE_SIZE - 1);
        disassemble(start, new AddressSet(start, end));
        println("disassembled 0x" + Long.toHexString(BASE) + " .. 0x" + Long.toHexString(BASE + CODE_SIZE));
    }
}