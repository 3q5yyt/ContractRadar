package com.contractradar.service;

import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.contractradar.entity.AdminUser;
import com.contractradar.entity.AnalysisRecord;
import com.contractradar.entity.AppUser;
import com.contractradar.entity.ContractTemplate;
import com.contractradar.entity.Feedback;
import com.contractradar.entity.LawArticle;
import com.contractradar.entity.RiskRule;
import com.contractradar.mapper.AdminUserMapper;
import com.contractradar.mapper.AnalysisRecordMapper;
import com.contractradar.mapper.AppUserMapper;
import com.contractradar.mapper.ContractTemplateMapper;
import com.contractradar.mapper.FeedbackMapper;
import com.contractradar.mapper.LawArticleMapper;
import com.contractradar.mapper.RiskRuleMapper;
import org.springframework.boot.CommandLineRunner;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;

@Component
public class DataInitializer implements CommandLineRunner {

    private static final String STANDARD_TEMPLATE_CONTENT = """
            第一条 房屋基本情况
            甲方将位于北京市朝阳区望京街道望京西园 3 号楼 2 单元 501 的房屋出租给乙方居住，建筑面积 68 平方米，房屋权属证书号为京（2024）朝阳不动产权第 1234567 号。

            第二条 租赁期限
            租赁期自 2026 年 7 月 1 日起至 2027 年 6 月 30 日止，共计 12 个月。租赁期满，乙方如需续租，应提前 30 日书面通知甲方，经甲方同意后重新签订合同。

            第三条 租金及支付方式
            房屋租金为每月人民币 6000 元（大写：陆仟元整），押一付三。乙方应在每季度开始前 15 日支付下一季度租金。租金支付方式为银行转账，收款账户以甲方书面通知为准。

            第四条 押金
            乙方应于签订本合同时向甲方支付押金人民币 6000 元（大写：陆仟元整）。押金用于担保乙方履行本合同项下义务。

            第五条 押金退还
            租赁期满或合同解除后，乙方提前退租的，押金不予退还；乙方正常退租的，押金在扣除房屋及设施损坏赔偿、未结清费用后，于 30 日内无息退还。

            第六条 违约责任
            乙方提前退租的，押金不予退还，并应支付两个月租金作为违约金；乙方逾期支付租金的，每逾期一日按应付租金的 1% 支付滞纳金。

            第七条 维修责任
            租赁期间，房屋及室内设施设备（包括但不限于水管、电路、门窗、家电、家具）的维修由乙方负责，维修费用由乙方承担。甲方不承担任何维修义务。

            第八条 转租
            未经甲方书面同意，乙方不得将房屋转租、转借给第三人，否则甲方有权解除合同，押金不予退还。

            第九条 租金调整
            租赁期内，甲方有权根据市场行情每年调整租金，调整幅度不超过上一年度租金的 10%，乙方应按调整后的租金支付。

            第十条 合同解除
            甲方有权提前 30 日通知乙方解除本合同，且不承担违约责任；乙方提前解除合同的，应提前 60 日通知甲方，并支付两个月租金作为违约金。

            第十一条 安全责任
            租赁期间，房屋内发生的一切安全事故（包括但不限于火灾、触电、漏水、盗窃、人身伤害），均由乙方自行承担，甲方不承担任何责任。

            第十二条 费用承担
            租赁期间的水费、电费、燃气费、物业费、供暖费、网络费均由乙方承担。

            第十三条 房屋交接
            甲方应于交房时与乙方共同清点室内物品，形成《房屋设施及物品清单》作为本合同附件。退租时双方按清单验收。

            第十四条 争议解决
            本合同履行过程中发生争议，双方应协商解决；协商不成的，任何一方均可向甲方所在地人民法院提起诉讼。

            第十五条 房屋检查
            甲方有权在提前 24 小时通知乙方后进入房屋进行检查、维修或带人看房；乙方应予以配合。

            第十六条 其他约定
            本合同一式两份，甲乙双方各执一份，自双方签字（盖章）之日起生效。未尽事宜，双方可另行签订补充协议。
            """;

    private final AdminUserMapper adminUserMapper;
    private final AppUserMapper appUserMapper;
    private final ContractTemplateMapper templateMapper;
    private final RiskRuleMapper riskRuleMapper;
    private final LawArticleMapper lawArticleMapper;
    private final AnalysisRecordMapper analysisRecordMapper;
    private final FeedbackMapper feedbackMapper;
    private final PasswordEncoder passwordEncoder;
    private final javax.sql.DataSource dataSource;

    public DataInitializer(AdminUserMapper adminUserMapper,
                           AppUserMapper appUserMapper,
                           ContractTemplateMapper templateMapper,
                           RiskRuleMapper riskRuleMapper,
                           LawArticleMapper lawArticleMapper,
                           AnalysisRecordMapper analysisRecordMapper,
                           FeedbackMapper feedbackMapper,
                           PasswordEncoder passwordEncoder, javax.sql.DataSource dataSource) {
        this.adminUserMapper = adminUserMapper;
        this.appUserMapper = appUserMapper;
        this.templateMapper = templateMapper;
        this.riskRuleMapper = riskRuleMapper;
        this.lawArticleMapper = lawArticleMapper;
        this.analysisRecordMapper = analysisRecordMapper;
        this.feedbackMapper = feedbackMapper;
        this.passwordEncoder = passwordEncoder;
        this.dataSource = dataSource;
    }

    @Override
    public void run(String... args) {
        ensureTemplateJsonColumn();
        ensureLawArticleColumns();
        if (adminUserMapper.selectCount(null) == 0) {
            AdminUser admin = new AdminUser();
            admin.setUsername("admin");
            admin.setPassword(passwordEncoder.encode("123456"));
            admin.setName("系统管理员");
            admin.setRole("ADMIN");
            admin.setStatus(1);
            admin.setCreatedAt(LocalDateTime.now());
            adminUserMapper.insert(admin);
        } else {
            migrateDefaultAdminPassword();
        }

        if (appUserMapper.selectCount(null) == 0) {
            insertUser("student01", "王同学", "13800000001", 1, 9);
            insertUser("student02", "李同学", "13800000002", 1, 7);
            insertUser("student03", "赵同学", "13800000003", 0, 5);
        }
        ensureDefaultAvatars();

        if (templateMapper.selectCount(null) == 0) {
            insertTemplate("标准租房合同（北京）", "整租", STANDARD_TEMPLATE_CONTENT, 1, 2);
            insertTemplate("合租租房合同", "合租",
                    "第一条 房屋及公共区域\n第二条 租期与租金\n第三条 水电物业分摊\n第四条 押金与退租", 1, 4);
            insertTemplate("简易租房合同", "整租",
                    "第一条 房屋信息\n第二条 租期\n第三条 租金与押金\n第四条 维修责任", 0, 6);
        }
        ensureExportTemplate("修订导出·费用优先（结构模板）", """
                {"sections":[
                  {"title":"一、费用约定","keywords":"租金,押金,费用","content":"费用及支付方式：待填写"},
                  {"title":"二、房屋与租期","keywords":"房屋,租期,期限","content":"房屋地址：{{address}}；租赁期限：待填写"},
                  {"title":"三、履行与争议","keywords":"维修,违约,解除,争议","content":"相关约定：待填写"}
                ]}
                """);
        ensureExportTemplate("修订导出·履约优先（结构模板）", """
                {"sections":[
                  {"title":"一、履约保障","keywords":"维修,违约,解除,争议","content":"履约约定：待填写"},
                  {"title":"二、基本信息","keywords":"房屋,租期,期限","content":"合同：{{contractName}}；当事人：{{parties}}；地址：{{address}}；签署日期：{{signedDate}}"},
                  {"title":"三、款项结算","keywords":"租金,押金,费用","content":"结算约定：待填写"}
                ]}
                """);

        if (riskRuleMapper.selectCount(null) == 0) {
            insertRiskRule("押金与租金", "押金,不退,折旧费,涨租", "high",
                    "押金应优先抵扣实际损失，不能一律没收；单方涨租也应双方协商。",
                    "改为押金在扣除实际损失后返还，租期内租金保持不变。");
            insertRiskRule("违约金", "违约金,两个月租金,滞纳金", "high",
                    "押金不退再加两个月租金可能构成双重惩罚，违约金应与实际损失匹配。",
                    "违约金调整为一个月租金，滞纳金降到合理比例。");
            insertRiskRule("维修责任", "维修,设施,水管,电路", "high",
                    "房屋主体结构和自然损耗通常由出租人维修，不能全部转嫁给承租人。",
                    "区分自然损耗与人为损坏，前者由房东承担。");
            insertRiskRule("转租与退租", "转租,转借,押金不退", "medium",
                    "转租需经房东同意，但押金全部不退作为后果过重。",
                    "未经同意转租可解除合同，押金按实际损失结算。");
            insertRiskRule("提前解约", "提前解约,无责解约,卖房", "high",
                    "房东可无责解约而承租人高额赔偿，权利义务不对等。",
                    "双方对等：提前 30 天通知，各承担一个月租金违约金。");
            insertRiskRule("免责与争议", "免责,安全事故,管辖,法院", "medium",
                    "造成人身损害的免责条款可能无效；管辖约定应便于双方维权。",
                    "按过错划分安全责任，争议由房屋所在地法院管辖。");
        }

        if (lawArticleMapper.selectCount(null) == 0) {
            insertLaw("《中华人民共和国民法典》", "第五百八十五条",
                    "约定的违约金过分高于造成的损失的，人民法院或者仲裁机构可以根据当事人的请求予以适当减少。",
                    "违约金,过高,调整", "2021-01-01");
            insertLaw("《中华人民共和国民法典》", "第七百一十二条",
                    "出租人应当履行租赁物的维修义务，但是当事人另有约定的除外。",
                    "维修,出租人,义务", "2021-01-01");
            insertLaw("《中华人民共和国民法典》", "第七百一十六条",
                    "承租人经出租人同意，可以将租赁物转租给第三人；未经同意转租的，出租人可以解除合同。",
                    "转租,同意,解除", "2021-01-01");
            insertLaw("《中华人民共和国民法典》", "第五百零六条",
                    "合同中的下列免责条款无效：造成对方人身损害的；因故意或者重大过失造成对方财产损失的。",
                    "免责,人身损害,无效", "2021-01-01");
            insertLaw("《中华人民共和国民法典》", "第四百九十七条",
                    "提供格式条款一方不合理地免除或者减轻其责任、加重对方责任、限制对方主要权利的，该格式条款无效。",
                    "格式条款,无效,公平", "2021-01-01");
            insertLaw("《中华人民共和国民事诉讼法》", "第三十五条",
                    "合同纠纷当事人可以书面协议选择与争议有实际联系的地点的人民法院管辖。",
                    "管辖,协议,法院", "2023-09-01");
        }

        if (analysisRecordMapper.selectCount(null) == 0) {
            List<AnalysisRecord> records = new ArrayList<>();
            records.add(insertAnalysis(1L, "房屋租赁合同", 78, 5, 4, 0,
                    "押金退还、违约金、维修责任和安全免责条款对承租人明显不利，建议重点协商第 5、6、7、10、11 条。",
                    "mock", 6));
            records.add(insertAnalysis(2L, "合租合同", 62, 3, 3, 1,
                    "合租费用分摊和退租条款需要进一步明确，押金退还未约定具体时限。",
                    "api", 4));
            records.add(insertAnalysis(1L, "标准租房合同（北京）", 35, 1, 2, 2,
                    "整体风险可控，建议补充押金退还时限和维修责任划分。",
                    "api", 2));
            records.add(insertAnalysis(3L, "简易租房合同", 71, 4, 2, 0,
                    "维修责任和提前解约条款风险较高，建议在签约前修改。",
                    "mock", 1));

            if (feedbackMapper.selectCount(null) == 0 && !records.isEmpty()) {
                insertFeedback(records.get(0).getId(), 1L,
                        "第 6 条违约金的分析很准确，希望能增加押金退还时限的建议。", 0, 1);
                insertFeedback(records.get(1).getId(), 2L,
                        "合租费用分摊的提示有用，但希望支持更多合租场景。", 1, 2);
                insertFeedback(records.get(2).getId(), 1L,
                        "报告里的法条依据很清楚，建议增加导出 PDF。", 0, 3);
            }
        }
    }

    private void ensureTemplateJsonColumn() {
        try (var connection = dataSource.getConnection();
             var statement = connection.createStatement()) {
            boolean mysql = connection.getMetaData().getDatabaseProductName().toLowerCase().contains("mysql");
            statement.execute(mysql
                    ? "ALTER TABLE contract_template ADD COLUMN template_json LONGTEXT NULL"
                    : "ALTER TABLE contract_template ADD COLUMN IF NOT EXISTS template_json TEXT");
            if (mysql) {
                statement.execute("ALTER TABLE contract_template MODIFY COLUMN template_json LONGTEXT NULL");
            }
        } catch (java.sql.SQLException e) {
            String message = e.getMessage() == null ? "" : e.getMessage().toLowerCase();
            if (!(message.contains("duplicate column") || message.contains("duplicate field")
                    || message.contains("already exists"))) {
                throw new IllegalStateException("Unable to ensure contract_template.template_json exists", e);
            }
        }
    }

    private void ensureLawArticleColumns() {
        try (var connection = dataSource.getConnection();
             var statement = connection.createStatement()) {
            boolean mysql = connection.getMetaData().getDatabaseProductName().toLowerCase().contains("mysql");
            String[] sqls = mysql
                    ? new String[]{
                        "ALTER TABLE law_article ADD COLUMN source_url VARCHAR(500) NULL",
                        "ALTER TABLE law_article ADD COLUMN verified INT DEFAULT 0"}
                    : new String[]{
                        "ALTER TABLE law_article ADD COLUMN IF NOT EXISTS source_url VARCHAR(500)",
                        "ALTER TABLE law_article ADD COLUMN IF NOT EXISTS verified INT DEFAULT 0"};
            for (String sql : sqls) {
                try {
                    statement.execute(sql);
                } catch (java.sql.SQLException e) {
                    String message = e.getMessage() == null ? "" : e.getMessage().toLowerCase();
                    if (!(message.contains("duplicate column") || message.contains("duplicate field")
                            || message.contains("already exists"))) {
                        throw e;
                    }
                }
            }
        } catch (java.sql.SQLException e) {
            throw new IllegalStateException("Unable to ensure law_article source columns exist", e);
        }
    }

    /**
     * 兼容旧数据库：旧版本默认管理员密码为 admin123，统一迁移为 123456。
     * 只迁移仍在使用旧默认密码的账号，不覆盖手工改过的密码。
     */
    private void migrateDefaultAdminPassword() {
        AdminUser admin = adminUserMapper.selectOne(
                Wrappers.<AdminUser>lambdaQuery().eq(AdminUser::getUsername, "admin"));
        if (admin != null && passwordEncoder.matches("admin123", admin.getPassword())) {
            admin.setPassword(passwordEncoder.encode("123456"));
            adminUserMapper.updateById(admin);
        }
    }

    private void ensureDefaultAvatars() {
        List<AppUser> users = appUserMapper.selectList(null);
        for (AppUser user : users) {
            if (user.getAvatar() == null || user.getAvatar().isBlank()) {
                user.setAvatar("emerald");
                appUserMapper.updateById(user);
            }
        }
    }

    private void insertUser(String username, String nickname, String phone, int status, int daysAgo) {
        AppUser user = new AppUser();
        user.setUsername(username);
        user.setPassword(passwordEncoder.encode("123456"));
        user.setNickname(nickname);
        user.setPhone(phone);
        user.setAvatar(username.equals("student02") ? "gold" : (username.equals("student03") ? "blue" : "emerald"));
        user.setStatus(status);
        user.setCreatedAt(LocalDateTime.now().minusDays(daysAgo));
        appUserMapper.insert(user);
    }

    private void insertTemplate(String name, String category, String content, int status, int daysAgo) {
        ContractTemplate template = new ContractTemplate();
        template.setName(name);
        template.setCategory(category);
        template.setContent(content);
        template.setStatus(status);
        template.setUpdatedAt(LocalDateTime.now().minusDays(daysAgo));
        templateMapper.insert(template);
    }

    private void ensureExportTemplate(String name, String json) {
        if (templateMapper.selectCount(Wrappers.<ContractTemplate>lambdaQuery()
                .eq(ContractTemplate::getName, name)) != 0) return;
        ContractTemplate template = new ContractTemplate();
        template.setName(name);
        template.setCategory("修订导出");
        template.setContent("结构化导出模板：仅整理用户提交的修订条款；缺失章节的草稿须确认。");
        template.setTemplateJson(json);
        template.setStatus(1);
        template.setUpdatedAt(LocalDateTime.now());
        templateMapper.insert(template);
    }

    private void insertRiskRule(String riskType, String keywords, String level,
                                String explanation, String suggestion) {
        RiskRule rule = new RiskRule();
        rule.setRiskType(riskType);
        rule.setKeywords(keywords);
        rule.setLevel(level);
        rule.setExplanation(explanation);
        rule.setSuggestion(suggestion);
        rule.setStatus(1);
        rule.setUpdatedAt(LocalDateTime.now());
        riskRuleMapper.insert(rule);
    }

    private void insertLaw(String lawName, String articleNo, String content,
                           String keywords, String effectiveDate) {
        LawArticle law = new LawArticle();
        law.setLawName(lawName);
        law.setArticleNo(articleNo);
        law.setContent(content);
        law.setKeywords(keywords);
        law.setEffectiveDate(effectiveDate);
        law.setStatus(1);
        law.setUpdatedAt(LocalDateTime.now());
        lawArticleMapper.insert(law);
    }

    private AnalysisRecord insertAnalysis(Long userId, String contractName, int score,
                                          int high, int medium, int low, String summary,
                                          String source, int daysAgo) {
        AnalysisRecord record = new AnalysisRecord();
        record.setUserId(userId);
        record.setContractName(contractName);
        record.setOverallScore(score);
        record.setHighCount(high);
        record.setMediumCount(medium);
        record.setLowCount(low);
        record.setSummary(summary);
        record.setSource(source);
        record.setResultJson("{}");
        record.setCreatedAt(LocalDateTime.now().minusDays(daysAgo));
        analysisRecordMapper.insert(record);
        return record;
    }

    private void insertFeedback(Long analysisId, Long userId, String content, int status, int daysAgo) {
        Feedback feedback = new Feedback();
        feedback.setAnalysisId(analysisId);
        feedback.setUserId(userId);
        feedback.setContent(content);
        feedback.setStatus(status);
        feedback.setCreatedAt(LocalDateTime.now().minusDays(daysAgo));
        feedbackMapper.insert(feedback);
    }
}