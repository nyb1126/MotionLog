# 04 业务规则与计算合同
## 通用校验
完成会话 startAt≤endAt≤当前时间（允许设备时钟 60 秒误差）；durationSec 1..86400，movingSec 若填 1..durationSec；历史补录 endAt=startAt+durationSec，实时 endAt 为结束墙钟时间且不要求两者相减等于有效时长。日期区间按训练归属日，起止包含；未来只允许计划。RPE 1..10，评分 1..5，心率 1..300 bpm，能量 0..20000 kcal。备注≤4000 字符、标题/名称≤100、场馆≤200；去掉首尾空白，名称非空。距离 0<d≤1,000,000 m，重量 0..1000kg，次数 1..100000；各组时间≤会话时长；空值 nil，0 不替代缺失。浮点使用 Double，计算时不提前舍入，显示时按单位四舍五入。完成后不允许直接变为活动态，编辑通过独立草稿事务提交；重复保存同 UUID 更新而非新增。

## 游泳
poolLengthM 5..200，公开水域为空；允许半趟练习。分组 plannedRepeats 1..1000；completedRepeats 0..planned；repDistanceM>0。组距离 D=actualDistanceM（如填写）否则 completedRepeats×repDistanceM；completedRepeats=0 且实际距离>0 表示未完成整趟但实际游进，视为完成部分；D=0 不计。actualDistanceM 允许为0，若大于计划总距离需先增加计划距离/次数。quick 模式 quickDistanceM>0；sets 模式 quick 字段清空；模式切换需确认且不同时保留两套有效数据。
器材枚举 board/backFloat/fins/pullBuoy/snorkel/other；nil 未知，[] 明确无辅助；不提供与器材并存的 none 值。连续距离仅器材 [] 且 drill=full 才可填，0<最长≤该组距离；不能把 4×25m 直接认作连续 100m；未填时不推测；quick 同样需明确无辅助才可填。专项自评、教练备注可空。组游进和休息已填值的总和不得超过 durationSec；缺失表示部分覆盖，不能用总课时减去已知休息推算未知游进。
游泳距离=sum(有效组 D) 或 quickDistanceM。配速=100×Σ(有效配对游进秒数)/Σ(相同配对距离)，quick 使用 Workout.movingSec。详细模式以组为配对来源，不再重复计 Workout.movingSec；该字段可显示但不参与该模式配速。筛选泳姿/器材只聚合可匹配明细或明确属性的 quick；混合、未知不得猜测；训练次数/总时长保持会话级筛选，专项筛选后标注「分组距离/配速」。最长无辅助纪录=max(有效手填最长)，无数据显示—。学习曲线按日期排序，同日取最大。SWOLF 不纳入 P0（无单趟采样模型）。

## 力量
weighted: weightKg≥0、reps>0（0kg 可记录但不算负重纪录）；bodyweight: reps>0、weightKg 可选额外负重，统计独立；timed: durationSec>0；distance: distanceM>0，附加重量可选。组类型 warmup/work/drop/failure。仅 completed=true 计入；训练量=sum(weightKg×reps) 限 weighted 且 kind 非 warmup。热身量单列；不把纯自重体重估入训练量；最大重量仅有效 weighted 非热身组；次数纪录按同一动作与计量模式；动作总量按 ID 而非名称。组完成后如自动休息启用，立即用 restSec 或默认 90s 创建倒计时；未完成组不计统计。

## 有氧与身体
run/walk/cycle 可手填距离，movingSec 可选；跑步/步行配速=1000×movingSec/distanceM；骑行速度=3.6×distanceM/movingSec；汇总按相同有效配对加权，非平均配速再平均。rope count>0 可选，每分钟次数=60×count/movingSec，仅有时长但无实际运动秒数时不计算；瑜伽/拉伸/球类/其他以时长为主；other 名称必填。只在用户手填或测量来源存在时显示心率和热量，不估算。身体指标 weight 1..500kg、bodyFat 0..100%、围度 1..300cm；同日趋势取最新测量时间（相同时 UUID 稳定排序），历史保留所有条目。

## 统计、目标、课程和计划
completed 每条计一次；总时长=sum(durationSec)，含会话内休息，不含主动暂停。不同运动距离不合成无意义总量；按类型/子类型展示。周一至周日、自然月、自然年；自定义包含首尾；以本机当前日期决定默认期间，训练按保存 zoneID 的日期归属。对比上一同长度自然周期（自定义按等天数），(本期-上期)/上期×100%；上期0 显示无可比基准。没有任何有效距离/配速样本显示—；次数/时长没有记录时为0。图表缺失点断开；无记录的次数/时长柱为0。删除/编辑后从原始记录重算，不维护易失真的累加器。
目标仅统计其有效起止日与当前周期交集；sessions 为整数次数、duration 为秒、swimDistance 为米（仅 swim）；目标>0；进度=实际/目标，数值允许>100%，进度条最多100%。
课程总=purchased+bonus，已用=priorUsed+关联有效课程数，剩余=总-已用；禁止超过总量和重复课号，课号由用户指定或取未用的最小正整数（priorUsed 视为已占 1..priorUsed）；取消关联不删除训练，删除训练释放课时；单节费用不自动推断，展示总价可选。课程包修改不得少于已用。
计划 recurrence 在 plan.zoneID 按本地日历展开，[] 仅 startDay 一次，非空按 weekdays，endDay 含当日；未生成 occurrence 即待完成，done/skipped 持久化；只允许关联同类型 completed Workout，训练归属日与 occurrence 日期一致；同一训练不得重复完成多个计划。模板生成独立草稿，不自动完成计划；删除记录恢复待完成。提醒是本地通知，拒绝权限不阻断业务。
