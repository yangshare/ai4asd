"""练习三领域课程目录唯一数据源（规格 2026-12-19-practice-courses-design §6）。

口径：课程 ID 与数量严格对齐 `docs/竞品分析/业务模块/` 的 36/30/35 门；
课程名称与卡片集按课程图标展示的真实主题命名（竞品清单.md 的名称多为
字符串池邻近配对噪声，与图标/实锤词表冲突，用户已确认以图标主题为准）。

由 tools/gen_course_catalog.py 读取并生成 assets/content/courses/*.json；
由 tools/fetch_course_cards.py 与 tools/gen_course_audio.py 读取 words.json
补齐图卡与词音。修改本文件后重新运行上述三个脚本。
"""

# 现有 8 类词库 67 词（assets/content/words/*.json）的 wordId，课程可直接复用。
EXISTING = {
    "food": [
        "food_binggan", "food_suannai", "food_miantiao", "food_mifan",
        "food_jidan", "food_mianbao", "food_baozi", "food_tang",
        "food_tangguo", "food_xiangchang",
    ],
    "fruit": [
        "fruit_caomei", "fruit_juzi", "fruit_li", "fruit_pingguo",
        "fruit_putao", "fruit_tao", "fruit_xiangjiao", "fruit_xigua",
    ],
    "daily": [
        "daily_beizi", "daily_shaozi", "daily_wan", "daily_maojin",
        "daily_yashua", "daily_shuzi", "daily_xiangzao", "daily_zhijin",
        "daily_qiu",
    ],
    "animal": [
        "animal_gou", "animal_mao", "animal_niao", "animal_niu",
        "animal_tuzi", "animal_yazi", "animal_yu", "animal_zhu",
    ],
    "body": [
        "body_bizi", "body_duzi", "body_erduo", "body_jiao",
        "body_shou", "body_toufa", "body_yanjing", "body_zuiba",
    ],
    "cloth": [
        "cloth_kuzi", "cloth_maozi", "cloth_shoutao", "cloth_waitao",
        "cloth_wazi", "cloth_weijin", "cloth_xie", "cloth_yifu",
    ],
    "vehicle": [
        "vehicle_chuan", "vehicle_feiji", "vehicle_gongjiao", "vehicle_huoche",
        "vehicle_motuoche", "vehicle_qiche", "vehicle_xiaofangche",
        "vehicle_zixingche",
    ],
    "action": [
        "action_chi", "action_he", "action_zou", "action_pao",
        "action_zuo", "action_shui", "action_xishou", "action_bao",
    ],
}

# 领域 2 逻辑思维课程的题型模板 id（对应 Dart 侧 LogicTemplate.id）。
LOGIC_TEMPLATE_IDS = {
    "logicMatch", "logicChoice", "logicClassify", "logicOrder", "logicMemory",
    "logicPlace",
}

# 课程专属新词条：set 键 → [(wordId, 中文名), ...]。
# 只服务练习课程，不写入 assets/content/words/（不进入日常词库与今日计划）。
NEW_WORDS = {
    "veg": [
        ("veg_baicai", "白菜"), ("veg_huanggua", "黄瓜"), ("veg_nangua", "南瓜"),
        ("veg_lajiao", "辣椒"), ("veg_tudou", "土豆"), ("veg_maodou", "毛豆"),
        ("veg_shengjiang", "生姜"), ("veg_kugua", "苦瓜"), ("veg_bailuobo", "白萝卜"),
        ("veg_huluobo", "胡萝卜"), ("veg_xilanhua", "西兰花"), ("veg_xihongshi", "西红柿"),
        ("veg_qiezi", "茄子"), ("veg_yumi", "玉米"), ("veg_dasuan", "大蒜"),
        ("veg_shanghaiqing", "上海青"), ("veg_juancai", "卷心菜"), ("veg_sigua", "丝瓜"),
        ("veg_yangcong", "洋葱"), ("veg_mogu", "蘑菇"), ("veg_xihulu", "西葫芦"),
        ("veg_ziganlan", "紫甘蓝"), ("veg_bocai", "菠菜"), ("veg_lianou", "莲藕"),
        ("veg_wandou", "豌豆"), ("veg_huacai", "花菜"), ("veg_dacong", "大葱"),
        ("veg_qincai", "芹菜"), ("veg_changdoujiao", "长豆角"), ("veg_sijidou", "四季豆"),
        ("veg_zhusun", "竹笋"), ("veg_hongshu", "红薯"), ("veg_donggua", "冬瓜"),
        ("veg_shanyao", "山药"),
    ],
    "fruit": [
        ("fruit_ningmeng", "柠檬"),
    ],
    "animal": [
        ("animal_changjinglu", "长颈鹿"), ("animal_daxiang", "大象"),
        ("animal_houzi", "猴子"), ("animal_shizi", "狮子"),
        ("animal_xiongmao", "熊猫"),
    ],
    "person": [
        ("person_baba", "爸爸"), ("person_mom", "妈妈"), ("person_yeye", "爷爷"),
        ("person_nainai", "奶奶"), ("person_gege", "哥哥"), ("person_jiejie", "姐姐"),
        ("person_didi", "弟弟"), ("person_meimei", "妹妹"), ("person_baobao", "宝宝"),
    ],
    "drink": [
        ("drink_niunai", "牛奶"), ("drink_guozhi", "果汁"), ("drink_shui", "水"),
        ("drink_cha", "茶"), ("drink_kafei", "咖啡"), ("drink_qishui", "汽水"),
        ("drink_kele", "可乐"),
    ],
    "toy": [
        ("toy_jimu", "积木"), ("toy_wawa", "娃娃"), ("toy_jiqiren", "机器人"),
        ("toy_pintu", "拼图"), ("toy_xiaoxiong", "小熊"), ("toy_fengzheng", "风筝"),
        ("toy_qiqiu", "气球"), ("toy_tuoluo", "陀螺"),
    ],
    "color": [
        ("color_hongse", "红色"), ("color_huangse", "黄色"), ("color_lanse", "蓝色"),
        ("color_lvse", "绿色"), ("color_chengse", "橙色"), ("color_zise", "紫色"),
        ("color_heise", "黑色"), ("color_baise", "白色"), ("color_fense", "粉色"),
    ],
    "shape": [
        ("shape_yuanxing", "圆形"), ("shape_zhengfangxing", "正方形"),
        ("shape_sanjiaoxing", "三角形"), ("shape_xingxing", "星形"),
        ("shape_changfangxing", "长方形"), ("shape_tuoyuanxing", "椭圆形"),
        ("shape_xinxing", "心形"), ("shape_lingxing", "菱形"),
    ],
    "furniture": [
        ("furniture_shafa", "沙发"), ("furniture_chuang", "床"),
        ("furniture_zhuozi", "桌子"), ("furniture_yizi", "椅子"),
        ("furniture_yigui", "衣柜"), ("furniture_shujia", "书架"),
        ("furniture_taideng", "台灯"), ("furniture_jingzi", "镜子"),
    ],
    "playground": [
        ("playground_huati", "滑梯"), ("playground_qiuqian", "秋千"),
        ("playground_qiaoqiaoban", "跷跷板"), ("playground_muma", "旋转木马"),
        ("playground_motianlun", "摩天轮"), ("playground_bengchuang", "蹦床"),
        ("playground_shakeng", "沙坑"), ("playground_yaoyaoma", "摇摇马"),
    ],
    "appliance": [
        ("appliance_dianshi", "电视"), ("appliance_bingxiang", "冰箱"),
        ("appliance_xiyiji", "洗衣机"), ("appliance_kongtiao", "空调"),
        ("appliance_dianfengshan", "电风扇"), ("appliance_weibolu", "微波炉"),
        ("appliance_diannao", "电脑"), ("appliance_xiangji", "相机"),
    ],
    "place": [
        ("place_shangdian", "商店"), ("place_chaoshi", "超市"),
        ("place_yiyuan", "医院"), ("place_xuexiao", "学校"),
        ("place_gongyuan", "公园"), ("place_yinhang", "银行"),
        ("place_canting", "餐厅"), ("place_tushuguan", "图书馆"),
    ],
    "habit": [
        ("habit_shuaya", "刷牙"), ("habit_xilian", "洗脸"), ("habit_xizao", "洗澡"),
        ("habit_shutou", "梳头"), ("habit_chuanyi", "穿衣"), ("habit_chifan", "吃饭"),
        ("habit_shuijiao", "睡觉"), ("habit_shangcesuo", "上厕所"),
    ],
    "weather": [
        ("weather_qingtian", "晴天"), ("weather_duoyun", "多云"),
        ("weather_xiayu", "下雨"), ("weather_xiaxue", "下雪"),
        ("weather_guafeng", "刮风"), ("weather_dalei", "打雷"),
        ("weather_caihong", "彩虹"), ("weather_yintian", "阴天"),
    ],
    "plant": [
        ("plant_shu", "树"), ("plant_hua", "花"), ("plant_cao", "草"),
        ("plant_yezi", "叶子"), ("plant_xianrenzhang", "仙人掌"),
        ("plant_zhuzi", "竹子"), ("plant_xiangrikui", "向日葵"),
        ("plant_meigui", "玫瑰"),
    ],
    "stationery": [
        ("stationery_qianbi", "铅笔"), ("stationery_gangbi", "钢笔"),
        ("stationery_xiangpi", "橡皮"), ("stationery_chizi", "尺子"),
        ("stationery_shubao", "书包"), ("stationery_benzi", "本子"),
        ("stationery_jiandao", "剪刀"), ("stationery_caibi", "彩笔"),
    ],
    "number": [
        ("number_1", "一"), ("number_2", "二"), ("number_3", "三"),
        ("number_4", "四"), ("number_5", "五"), ("number_6", "六"),
        ("number_7", "七"), ("number_8", "八"), ("number_9", "九"),
        ("number_10", "十"),
    ],
    "emotion": [
        ("emotion_kaixin", "开心"), ("emotion_shangxin", "伤心"),
        ("emotion_shengqi", "生气"), ("emotion_haipa", "害怕"),
        ("emotion_jingya", "惊讶"), ("emotion_lei", "累"),
        ("emotion_haixiu", "害羞"), ("emotion_pingjing", "平静"),
    ],
    "season": [
        ("season_chuntian", "春天"), ("season_xiatian", "夏天"),
        ("season_qiutian", "秋天"), ("season_dongtian", "冬天"),
    ],
    "time": [
        ("time_zaoshang", "早上"), ("time_zhongwu", "中午"),
        ("time_xiawu", "下午"), ("time_wanshang", "晚上"),
        ("time_jintian", "今天"), ("time_mingtian", "明天"),
        ("time_zuotian", "昨天"), ("time_shizhong", "时钟"),
    ],
    "instrument": [
        ("instrument_gu", "鼓"), ("instrument_gangqin", "钢琴"),
        ("instrument_jita", "吉他"), ("instrument_xiaotiqin", "小提琴"),
        ("instrument_laba", "喇叭"), ("instrument_dizi", "笛子"),
        ("instrument_lingdang", "铃铛"), ("instrument_muqin", "木琴"),
    ],
    "festive": [
        ("festive_jiaozi", "饺子"), ("festive_mantou", "馒头"),
        ("festive_zongzi", "粽子"), ("festive_tangyuan", "汤圆"),
        ("festive_yuebing", "月饼"), ("festive_niangao", "年糕"),
        ("festive_chunjuan", "春卷"),
    ],
    "money": [
        ("money_qian", "钱"), ("money_qianbao", "钱包"),
        ("money_yingbi", "硬币"), ("money_zhibi", "纸币"),
        ("money_yinhangka", "银行卡"), ("money_gouwudai", "购物袋"),
        ("money_shouji", "手机"), ("money_cunqianguan", "存钱罐"),
    ],
    "nature": [
        ("nature_mutou", "木头"), ("nature_shitou", "石头"),
        ("nature_shuzhi", "树枝"), ("nature_shazi", "沙子"),
        ("nature_nitu", "泥土"), ("nature_beike", "贝壳"),
        ("nature_songguo", "松果"),
    ],
    "build": [
        ("build_fangzi", "房子"), ("build_chengbao", "城堡"),
        ("build_qiao", "桥"), ("build_ta", "塔"),
        ("build_zhangpeng", "帐篷"), ("build_shandong", "山洞"),
        ("build_qiang", "墙"),
    ],
    "safety": [
        ("safety_honglvdeng", "红绿灯"), ("safety_banmaxian", "斑马线"),
        ("safety_jinzhixiyan", "禁止吸烟"), ("safety_anquanchukou", "安全出口"),
        ("safety_xiaoxindihua", "小心地滑"), ("safety_dangxinchudian", "当心触电"),
        ("safety_jinzhichumo", "禁止触摸"), ("safety_jinggao", "警告标志"),
    ],
    "direction": [
        ("direction_zuo", "左"), ("direction_you", "右"),
        ("direction_shang", "上"), ("direction_xia", "下"),
        ("direction_qian", "前"), ("direction_hou", "后"),
        ("direction_zhizou", "直走"), ("direction_zhuanwan", "转弯"),
    ],
    "job": [
        ("job_yisheng", "医生"), ("job_hushi", "护士"),
        ("job_jingcha", "警察"), ("job_xiaofangyuan", "消防员"),
        ("job_laoshi", "老师"), ("job_chushi", "厨师"),
        ("job_siji", "司机"), ("job_nongmin", "农民"),
        ("job_jingche", "警车"),
    ],
    "space": [
        ("space_shangmian", "上面"), ("space_xiamian", "下面"),
        ("space_limian", "里面"), ("space_waimian", "外面"),
        ("space_qianmian", "前面"), ("space_houmian", "后面"),
        ("space_pangbian", "旁边"), ("space_zhongjian", "中间"),
    ],
    "letter": [
        ("letter_a", "A"), ("letter_b", "B"), ("letter_c", "C"),
        ("letter_d", "D"), ("letter_e", "E"), ("letter_f", "F"),
        ("letter_g", "G"), ("letter_h", "H"),
    ],
    "scenery": [
        ("scenery_shan", "山"), ("scenery_he", "河"), ("scenery_hai", "海"),
        ("scenery_hu", "湖"), ("scenery_senlin", "森林"),
        ("scenery_pubu", "瀑布"), ("scenery_shatan", "沙滩"),
        ("scenery_tiankong", "天空"),
    ],
    "tool": [
        ("tool_shoudiantong", "手电筒"), ("tool_yaoshi", "钥匙"),
        ("tool_suo", "锁"), ("tool_yusan", "雨伞"),
        ("tool_dianchi", "电池"), ("tool_chuizi", "锤子"),
    ],
    "festival": [
        ("festival_denglong", "灯笼"), ("festival_yanhua", "烟花"),
        ("festival_bianpao", "鞭炮"), ("festival_chunlian", "春联"),
        ("festival_hongbao", "红包"), ("festival_fuzi", "福字"),
    ],
    "home": [
        ("home_keting", "客厅"), ("home_woshi", "卧室"),
        ("home_chufang", "厨房"), ("home_weishengjian", "卫生间"),
        ("home_yangtai", "阳台"), ("home_shufang", "书房"),
    ],
    "own": [
        ("own_naiping", "奶瓶"), ("own_lingdai", "领带"), ("own_kouhong", "口红"),
        ("own_guazhang", "拐杖"), ("own_yanjing", "眼镜"),
    ],
    "src": [
        ("src_ji", "鸡"), ("src_yang", "羊"), ("src_mifeng", "蜜蜂"),
        ("src_xiaomai", "小麦"), ("src_shuidao", "水稻"), ("src_yangmao", "羊毛"),
    ],
}


# 同音 / 近音易混词对：同一道选择题的候选卡中不与目标词同时出现。
# 由 gen_course_catalog.py 双向写入课程新词的 confusables 字段。
CONFUSABLE_PAIRS = [
    ("shape_xinxing", "shape_xingxing"),  # 心形 xīn xíng / 星形 xīng xíng
]


def _ids(set_key):
    return [word_id for word_id, _name in NEW_WORDS[set_key]]


# 课程卡片集：wordId 列表（复用现有词直接写现有 wordId）。
CARD_SETS = {
    "food": list(EXISTING["food"]),
    "fruit": list(EXISTING["fruit"]) + _ids("fruit"),
    "animal": list(EXISTING["animal"]) + _ids("animal"),
    "body": list(EXISTING["body"]),
    "cloth": list(EXISTING["cloth"]),
    "vehicle": list(EXISTING["vehicle"]),
    "action": list(EXISTING["action"]),
    "daily": list(EXISTING["daily"]),
    "veg": _ids("veg"),
    "person": _ids("person"),
    "drink": _ids("drink") + ["food_suannai"],
    "toy": _ids("toy"),
    "color": _ids("color"),
    "shape": _ids("shape"),
    "furniture": _ids("furniture"),
    "playground": _ids("playground"),
    "appliance": _ids("appliance"),
    "place": _ids("place"),
    "habit": _ids("habit") + ["action_xishou"],
    "weather": _ids("weather"),
    "plant": _ids("plant"),
    "stationery": _ids("stationery"),
    "number": _ids("number"),
    "emotion": _ids("emotion"),
    "season": _ids("season"),
    "time": _ids("time"),
    "instrument": _ids("instrument"),
    "festive": _ids("festive") + ["food_baozi"],
    "money": _ids("money"),
    "nature": _ids("nature") + ["plant_yezi"],
    "build": _ids("build") + ["toy_jimu"],
    "safety": _ids("safety"),
    "direction": _ids("direction"),
    # job_jingche 是领域 2 题目专属素材（spec §6.3），不进领域 1/3 职业卡片集。
    "job": [w for w in _ids("job") if w != "job_jingche"],
    "space": _ids("space"),
    "letter": _ids("letter"),
    "scenery": _ids("scenery"),
    "tool": _ids("tool"),
    "festival": _ids("festival"),
    "home": _ids("home"),
    "mixed": [
        "fruit_pingguo", "fruit_xiangjiao", "veg_huluobo", "veg_xihongshi",
        "animal_gou", "animal_mao", "vehicle_qiche", "vehicle_gongjiao",
    ],
}

# 99 门课程：(courseId, 课程名, 卡片集键/领域 2 题型模板 id, 图标词 wordId)
COURSES = {
    1: [
        ("10101", "蔬菜", "veg", "veg_huluobo"),
        ("10102", "水果", "fruit", "fruit_ningmeng"),
        ("10103", "动物", "animal", "animal_changjinglu"),
        ("10104", "交通工具", "vehicle", "vehicle_qiche"),
        ("10105", "生活用品", "daily", "daily_beizi"),
        ("10106", "常见物品", "tool", "tool_shoudiantong"),
        ("10107", "身体部位", "body", "body_shou"),
        ("10108", "人物", "person", "person_baobao"),
        ("10109", "动作", "action", "action_pao"),
        ("10110", "衣物", "cloth", "cloth_yifu"),
        ("10111", "食物", "food", "food_mianbao"),
        ("10112", "饮料", "drink", "drink_guozhi"),
        ("10113", "玩具", "toy", "toy_jimu"),
        ("10114", "颜色", "color", "color_hongse"),
        ("10115", "形状", "shape", "shape_zhengfangxing"),
        ("10116", "居家场所", "home", "home_keting"),
        ("10117", "场所", "place", "place_shangdian"),
        ("10118", "家用电器", "appliance", "appliance_xiangji"),
        ("10119", "家具", "furniture", "furniture_shafa"),
        ("10120", "职业", "job", "job_yisheng"),
        ("10121", "天气", "weather", "weather_duoyun"),
        ("10122", "自然", "plant", "plant_shu"),
        ("10123", "自然场所", "scenery", "scenery_shan"),
        ("10124", "教学用具", "stationery", "stationery_qianbi"),
        ("10125", "数字", "number", "number_3"),
        ("10126", "表情与感觉", "emotion", "emotion_kaixin"),
        ("10127", "季节", "season", "season_chuntian"),
        ("10128", "时间", "time", "time_shizhong"),
        ("10129", "乐器", "instrument", "instrument_gu"),
        ("10130", "植物与花朵", "plant", "plant_meigui"),
        ("10131", "节日", "festive", "festive_zongzi"),
        ("10132", "货币", "money", "money_qianbao"),
        ("10133", "质地", "nature", "nature_mutou"),
        ("10134", "立体形状", "build", "build_fangzi"),
        ("10135", "安全标识", "safety", "safety_honglvdeng"),
        ("10136", "方向", "direction", "direction_zhuanwan"),
    ],
    2: [
        ("20101", "相同配对", "logicMatch", "cloth_shoutao"),
        ("20102", "相似配对", "logicMatch", "cloth_wazi"),
        ("20103", "影子配对", "logicMatch", "animal_shizi"),
        ("20104", "分类", "logicClassify", "fruit_pingguo"),
        ("20105", "肯定与否定", "logicChoice", "answer_no"),
        ("20106", "排序", "logicOrder", "number_3"),
        ("20107", "反义词", "logicChoice", "direction_zuo"),
        ("20108", "找规律", "logicChoice", "shape_xingxing"),
        ("20109", "怎么办", "logicChoice", "tool_yusan"),
        ("20110", "吃什么", "logicChoice", "animal_xiongmao"),
        ("20111", "住哪里", "logicChoice", "build_fangzi"),
        ("20112", "物品功能配对", "logicMatch", "daily_yashua"),
        ("20113", "物品所属权", "logicMatch", "own_naiping"),
        ("20114", "事物的来源", "logicMatch", "drink_niunai"),
        ("20115", "职业相关联", "logicMatch", "job_yisheng"),
        ("20116", "找不同", "logicChoice", "color_hongse"),
        ("20117", "找不一类", "logicChoice", "fruit_xiangjiao"),
        ("20118", "什么不见了", "logicMemory", "animal_tuzi"),
        ("20119", "方位", "logicPlace", "scene_fangwei_1"),
        ("20120", "哪里错了", "logicChoice", "daily_shuzi"),
        ("20121", "高阶分类", "logicClassify", "appliance_xiyiji"),
        ("20122", "分类对应(初阶)", "logicClassify", "fruit_juzi"),
        ("20123", "分类对应(中阶)", "logicClassify", "fruit_putao"),
        ("20124", "分类对应(高阶)", "logicClassify", "fruit_xigua"),
        ("20125", "逻辑推理(初阶)", "logicChoice", "person_gege"),
        ("20126", "逻辑推理(中阶)", "logicChoice", "person_jiejie"),
        ("20127", "逻辑推理(高阶)", "logicChoice", "animal_daxiang"),
        ("20128", "形状空间(初阶)", "logicChoice", "shape_yuanxing"),
        ("20129", "形状空间(中阶)", "logicChoice", "shape_sanjiaoxing"),
        ("20130", "形状空间(高阶)", "logicChoice", "toy_jimu"),
    ],
    3: [
        ("30101", "蔬菜", "veg", "veg_huluobo"),
        ("30102", "水果", "fruit", "fruit_ningmeng"),
        ("30103", "动物", "animal", "animal_changjinglu"),
        ("30104", "交通工具", "vehicle", "vehicle_qiche"),
        ("30105", "生活用品", "daily", "daily_beizi"),
        ("30106", "常见物品", "tool", "tool_shoudiantong"),
        ("30107", "身体部位", "body", "body_shou"),
        ("30108", "人物", "person", "person_baobao"),
        ("30109", "动作", "action", "action_pao"),
        ("30110", "衣物", "cloth", "cloth_yifu"),
        ("30111", "食物", "food", "food_mianbao"),
        ("30112", "饮料", "drink", "drink_guozhi"),
        ("30113", "玩具", "toy", "toy_jimu"),
        ("30114", "颜色", "color", "color_hongse"),
        ("30115", "形状", "shape", "shape_zhengfangxing"),
        ("30116", "居家场所", "home", "home_keting"),
        ("30117", "场所", "place", "place_shangdian"),
        ("30118", "家用电器", "appliance", "appliance_xiangji"),
        ("30119", "家具", "furniture", "furniture_shafa"),
        ("30120", "职业", "job", "job_yisheng"),
        ("30121", "天气", "weather", "weather_duoyun"),
        ("30122", "自然", "plant", "plant_shu"),
        ("30123", "自然场所", "scenery", "scenery_shan"),
        ("30124", "教学用具", "stationery", "stationery_qianbi"),
        ("30125", "表情与感觉", "emotion", "emotion_kaixin"),
        ("30126", "季节", "season", "season_chuntian"),
        ("30127", "时间", "time", "time_shizhong"),
        ("30128", "乐器", "instrument", "instrument_gu"),
        ("30129", "植物与花朵", "plant", "plant_meigui"),
        ("30130", "节日", "festive", "festive_zongzi"),
        ("30131", "质地", "nature", "nature_mutou"),
        ("30132", "立体形状", "build", "build_fangzi"),
        ("30133", "安全标识", "safety", "safety_honglvdeng"),
    ],
}
