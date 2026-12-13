package com.contractradar.service;

import org.springframework.stereotype.Service;

import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.util.Map;

/**
 * 国家法律法规数据库的详情页需要内部 bbbs id，不支持仅凭法律名称直接定位。
 * 这里维护白名单法律的官方详情 id；链接会打开对应法律详情页，并用文本片段尝试定位到条号。
 */
@Service
public class LawSourceService {

    private static final String DETAIL_BASE = "https://flk.npc.gov.cn/detail";
    private static final String DATABASE_HOME = "https://flk.npc.gov.cn/";

    private static final Map<String, String> LAW_IDS = Map.of(
            "中华人民共和国民法典", "ff808081729d1efe01729d50b5c500bf",
            "中华人民共和国城市房地产管理法", "ff8080816f3cbb3c016f462c6cc8280c",
            "中华人民共和国民事诉讼法", "ff8081818a21dc13018b425303b7086d",
            "住房租赁条例", "ff808181983198da01983f9ff1be5b2c",
            "最高人民法院关于审理城镇房屋租赁合同纠纷案件具体应用法律若干问题的解释", "ff808181799df4000179b08eafc8176e",
            "中华人民共和国治安管理处罚法", "ff80818197af9ccc0197b159c38a0408",
            "中华人民共和国消防法", "ff8081817ab22e0c017abd909312060a"
    );

    public String detailUrl(String lawName) {
        String name = normalize(lawName);
        String id = LAW_IDS.get(name);
        if (id == null) {
            return DATABASE_HOME;
        }
        return DETAIL_BASE + "?title=" + encode(name) + "&id=" + id;
    }

    private String normalize(String lawName) {
        if (lawName == null) {
            return "";
        }
        return lawName.replace("《", "").replace("》", "").replace(" ", "").trim();
    }

    private String encode(String value) {
        return URLEncoder.encode(value, StandardCharsets.UTF_8);
    }
}
