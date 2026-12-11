-- Fieldwork queue only. Never substitute unverified estimates for transfer_links.
CREATE TABLE IF NOT EXISTS transfer_survey (
    hub_name text PRIMARY KEY,
    checked_at timestamptz,
    notes text
);
INSERT INTO transfer_survey(hub_name) VALUES
('臺北車站'),('板橋'),('西門'),('忠孝復興'),('忠孝新生'),('古亭'),('公館'),('南港'),('松山'),('新埔'),
('大坪林'),('景安'),('東門'),('大安'),('中正紀念堂'),('中山'),('民權西路'),('南京復興'),('松江南京'),('市政府'),
('劍潭'),('士林'),('淡水'),('紅樹林'),('新北產業園區'),('三重'),('頭前庄'),('十四張'),('南港展覽館'),('北投')
ON CONFLICT DO NOTHING;
