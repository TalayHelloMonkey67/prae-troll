Config = {}

-- =========================================================================
-- PERMISSIONS & COMMANDS
-- =========================================================================
Config.Command = 'troll'              -- คำสั่งเปิดเมนูแกล้ง (/troll)
Config.Keybind = 'F10'                -- ปุ่มลัดเปิดเมนูแกล้ง (ตั้งเป็น '' หากไม่ต้องการ)
Config.ExitModeKey = 177              -- ปุ่มออกจากโหมดสิงร่าง / คุมรถ (177 = BACKSPACE / ESC)
Config.AcePermission = 'prae.admin'  -- สิทธิ์ ACE (รองรับ prae.admin, command.troll, group.admin)

-- รายชื่อแอดมินเพิ่มเติมด้วย Identifier (license / steam / discord)
Config.Admins = {
    ['license:4db9b71bfdf312fdfefa802b8d0029acac20d428'] = true,
}

-- =========================================================================
-- BRANDING & WEBHOOK
-- =========================================================================
Config.MenuTitle = 'แพร Troll Management'
Config.BrandShort = 'แพร'
Config.Webhook = '' -- ใส่ลิงก์ Discord Webhook เพื่อเก็บ Log (ถ้าต้องการ)

-- =========================================================================
-- PED MORPH LIST (รายการโมเดลสำหรับเปลี่ยนร่าง)
-- =========================================================================
Config.PedModels = {
    -- สัตว์ (Animals)
    { model = 'a_c_chimp',        label = 'ลิงชิมแปนซี (Chimp)',        cat = 'animal' },
    { model = 'a_c_pug',          label = 'หมาปั๊ก (Pug)',              cat = 'animal' },
    { model = 'a_c_chop',         label = 'หมาช็อป (Chop)',             cat = 'animal' },
    { model = 'a_c_cat_01',       label = 'แมว (Cat)',                  cat = 'animal' },
    { model = 'a_c_cow',          label = 'วัว (Cow)',                  cat = 'animal' },
    { model = 'a_c_pig',          label = 'หมู (Pig)',                  cat = 'animal' },
    { model = 'a_c_deer',         label = 'กวาง (Deer)',                cat = 'animal' },
    { model = 'a_c_mtlion',       label = 'เสือภูเขา (Mountain Lion)',   cat = 'animal' },
    { model = 'a_c_boar',         label = 'หมูป่า (Boar)',              cat = 'animal' },
    { model = 'a_c_hen',          label = 'ไก่ (Hen)',                  cat = 'animal' },
    { model = 'a_c_rat',          label = 'หนู (Rat)',                  cat = 'animal' },
    { model = 'a_c_crow',         label = 'อีกา (Crow)',                cat = 'animal' },

    -- ตัวละครแปลก / ฮาๆ (Funny & Special)
    { model = 's_m_y_clown_01',   label = 'ตัวตลก (Clown)',             cat = 'funny' },
    { model = 'u_m_y_zombie_01',  label = 'ซอมบี้ (Zombie)',            cat = 'funny' },
    { model = 's_m_m_movalien_01',label = 'เอเลี่ยน (Alien)',           cat = 'funny' },
    { model = 'ig_orleans',       label = 'บิ๊กฟุต (Bigfoot)',          cat = 'funny' },
    { model = 'u_m_y_imporage',   label = 'ฮีโร่ Impotent Rage',        cat = 'funny' },
    { model = 'u_m_y_rsranger_01',label = 'เรนเจอร์อวกาศ (Space Ranger)',cat = 'funny' },
    { model = 'u_m_y_pogo_01',    label = 'ลิงอวกาศ (Pogo)',            cat = 'funny' },
    { model = 's_m_y_mime',       label = 'นักแสดงใบ้ (Mime)',           cat = 'funny' },
    { model = 'a_m_m_hillbilly_01',label = 'ลุงบ้านนอก (Hillbilly)',    cat = 'funny' },
    { model = 's_f_y_stripper_01',label = 'สาวนักเต้น (Stripper)',      cat = 'funny' },
    { model = 'csb_cop',          label = 'ตำรวจ NPC (Cop)',            cat = 'funny' },
    { model = 's_m_m_paramedic_01',label = 'หมอ (Paramedic)',           cat = 'funny' },
}

-- =========================================================================
-- NPC DRIVER DESTINATIONS (จุดหมายปลายทางสำหรับให้ NPC ขับรถไปส่ง)
-- =========================================================================
Config.NpcDestinations = {
    { id = 'cruise',    label = 'ขับวนรอบเมืองเรื่อยๆ (ไม่จำกัดจุด)', coords = nil },
    { id = 'waypoint',  label = 'ขับไปจุด Waypoint ที่ปักบนแมพ',     coords = 'waypoint' },
    { id = 'airport',   label = 'สนามบินนานาชาติ (LSIA)',            coords = vector3(-1037.51, -2737.65, 20.17) },
    { id = 'mrpd',      label = 'สถานีตำรวจกลาง (Mission Row PD)',     coords = vector3(425.13, -979.55, 30.71) },
    { id = 'pier',      label = 'สวนสนุกท่าเรือ (Del Perro Pier)',    coords = vector3(-1649.12, -1089.38, 13.02) },
    { id = 'chiliad',   label = 'ยอดเขา Mount Chiliad',               coords = vector3(451.14, 5572.18, 796.68) },
    { id = 'sandy',     label = 'ทะเลทราย Sandy Shores',              coords = vector3(1961.24, 3740.15, 32.34) },
    { id = 'prison',    label = 'เรือนจำกลาง (Bolingbroke Prison)',   coords = vector3(1846.82, 2585.89, 45.67) },
    { id = 'casino',    label = 'คาสิโน (Diamond Casino)',            coords = vector3(925.33, 46.15, 81.11) },
    { id = 'paleto',    label = 'เมืองเหนือ (Paleto Bay)',            coords = vector3(-140.42, 6291.75, 31.49) },
}
