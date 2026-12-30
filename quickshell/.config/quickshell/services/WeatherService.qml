// ============================================================
// HAVA DURUMU SERVİSİ (Singleton) — qs-core weather
// wttr.in fetch + JSON parse + güneş/ay hesapları Rust tarafında.
// Burada yalnızca UI property'leri ve optimistic city güncellemesi var.
// ============================================================
pragma Singleton
import QtQuick
import qs.components

Item {
    id: root
    visible: false

    property string city: "Istanbul"
    property int temp: 0
    property string feelsLike: "0"
    property string humidity: "0"
    property string desc: "Yükleniyor..."
    // Sözleşme: ikon adı UZANTISIZ meteo slug'ıdır ("cloudy", "rain", ...).
    // Tüketiciler (DynamicIsland, WeatherIslandContent) bunu
    // bar/icons/weather/meteo/fill/<slug>.svg olarak çözer.
    property string icon: "cloudy"
    property string materialIcon: "cloud"

    property string uvIndex: "0"
    property string windSpeed: "0"
    property string windDir: ""
    property string visibility: "0"
    property string rainChance: "0"
    property string dewPoint: "0"

    property string tempFormatted: "0°"
    property string feelsLikeFormatted: "0°"
    property string dewPointFormatted: "Çiy: 0°"
    property string rainChanceFormatted: "%0"
    property string forecastMinMax: "Y: -° D: -°"

    property var forecast: []
    property var hourly: []
    property var daily: []
    property int pressure: 0
    property string pressureFormatted: "-- hPa"
    property int windGust: 0
    property int windDegree: 0
    property real precipToday: 0
    property string precipTodayText: "0 mm"
    property int avgHigh: 0
    property int avgLow: 0
    property real uvMax: 0
    property int todayRainMax: 0
    property real precipLast6h: 0
    property string precipLast6hText: "0 mm"
    property real precipNext24h: 0
    property string precipNext24hText: "0 mm"
    property string pressureTrend: "steady"
    property real latitude: 0
    property real longitude: 0
    property string moonrise24h: "--:--"
    property string moonPhaseSlug: "moon-full"
    property var mapTiles: []
    property real mapCenterX: 0
    property real mapCenterY: 0
    property string mapBase: ""
    property string mapRadar: ""
    property real mapMarkerX: 0.5
    property real mapMarkerY: 0.5
    property string mapAttribution: ""
    property int mapTileZ: 7
    property bool offline: false
    property bool radarStale: false
    property real radarTime: 0
    property string radarTimeLabel: "--:--"
    property string sunrise: "--:--"
    property string sunset: "--:--"
    property string sunrise24h: "--:--"
    property string sunset24h: "--:--"
    property string moonPhase: ""
    property string moonPhaseTR: ""
    property string moonPhaseImage: "dolunay.png"
    property string moonIllum: "0"

    property string feelsLikeDesc: "Yükleniyor..."
    property string uvLevel: "Düşük"
    property string uvDesc: "Yükleniyor..."
    property string visibilityDesc: "Yükleniyor..."
    property string rainLevel: "Beklenmiyor"
    property string rainDesc: "Yükleniyor..."
    property string humidityDesc: "Yükleniyor..."

    property real sunProgress: 0.5
    property bool isDay: true
    property real nightProgress: 0.0

    readonly property var _daysTR: ["Paz", "Pzt", "Sal", "Çar", "Per", "Cum", "Cmt"]

    function getDayName(dateStr) {
        var d = new Date(dateStr)
        if (isNaN(d.getTime())) return dateStr
        return _daysTR[d.getDay()]
    }

    function _normalizeIcon(v) {
        var s = String(v || "").replace(/\.svg$/i, "")
        return s !== "" ? s : "cloudy"
    }

    function fetchWeather() {
        core.send("weather_refresh", {})
    }

    function saveCity(name) {
        var c = String(name || "").trim()
        if (c === "") return
        city = c
        core.send("weather_set_city", { city: c })
    }

    CoreClient {
        id: core
        onMessage: function(topic, data) {
            if (topic !== "weather" || !data) return
            if (data.city !== undefined) root.city = data.city
            if (data.temp !== undefined) root.temp = data.temp
            if (data.feelsLike !== undefined) root.feelsLike = String(data.feelsLike)
            if (data.humidity !== undefined) root.humidity = String(data.humidity)
            if (data.desc !== undefined) root.desc = data.desc
            if (data.icon !== undefined) root.icon = root._normalizeIcon(data.icon)
            if (data.materialIcon !== undefined) root.materialIcon = data.materialIcon
            if (data.uvIndex !== undefined) root.uvIndex = String(data.uvIndex)
            if (data.windSpeed !== undefined) root.windSpeed = String(data.windSpeed)
            if (data.windDir !== undefined) root.windDir = data.windDir
            if (data.visibility !== undefined) root.visibility = String(data.visibility)
            if (data.rainChance !== undefined) root.rainChance = String(data.rainChance)
            if (data.dewPoint !== undefined) root.dewPoint = String(data.dewPoint)
            if (data.tempFormatted !== undefined) root.tempFormatted = data.tempFormatted
            if (data.feelsLikeFormatted !== undefined) root.feelsLikeFormatted = data.feelsLikeFormatted
            if (data.dewPointFormatted !== undefined) root.dewPointFormatted = data.dewPointFormatted
            if (data.rainChanceFormatted !== undefined) root.rainChanceFormatted = data.rainChanceFormatted
            if (data.forecastMinMax !== undefined) root.forecastMinMax = data.forecastMinMax
            if (data.forecast !== undefined) root.forecast = data.forecast
            if (data.hourly !== undefined) root.hourly = data.hourly
            if (data.daily !== undefined) root.daily = data.daily
            if (data.pressure !== undefined) root.pressure = data.pressure
            if (data.pressureFormatted !== undefined) root.pressureFormatted = data.pressureFormatted
            if (data.windGust !== undefined) root.windGust = data.windGust
            if (data.windDegree !== undefined) root.windDegree = data.windDegree
            if (data.precipToday !== undefined) root.precipToday = data.precipToday
            if (data.precipTodayText !== undefined) root.precipTodayText = data.precipTodayText
            if (data.avgHigh !== undefined) root.avgHigh = data.avgHigh
            if (data.avgLow !== undefined) root.avgLow = data.avgLow
            if (data.uvMax !== undefined) root.uvMax = data.uvMax
            if (data.todayRainMax !== undefined) root.todayRainMax = data.todayRainMax
            if (data.precipLast6h !== undefined) root.precipLast6h = data.precipLast6h
            if (data.precipLast6hText !== undefined) root.precipLast6hText = data.precipLast6hText
            if (data.precipNext24h !== undefined) root.precipNext24h = data.precipNext24h
            if (data.precipNext24hText !== undefined) root.precipNext24hText = data.precipNext24hText
            if (data.pressureTrend !== undefined) root.pressureTrend = data.pressureTrend
            if (data.latitude !== undefined) root.latitude = data.latitude
            if (data.longitude !== undefined) root.longitude = data.longitude
            if (data.moonrise24h !== undefined) root.moonrise24h = data.moonrise24h
            if (data.moonPhaseSlug !== undefined) root.moonPhaseSlug = data.moonPhaseSlug
            if (data.mapTiles !== undefined) root.mapTiles = data.mapTiles
            if (data.mapCenterX !== undefined) root.mapCenterX = data.mapCenterX
            if (data.mapCenterY !== undefined) root.mapCenterY = data.mapCenterY
            if (data.mapBase !== undefined) root.mapBase = data.mapBase
            if (data.mapRadar !== undefined) root.mapRadar = data.mapRadar
            if (data.mapMarkerX !== undefined) root.mapMarkerX = data.mapMarkerX
            if (data.mapMarkerY !== undefined) root.mapMarkerY = data.mapMarkerY
            if (data.mapAttribution !== undefined) root.mapAttribution = data.mapAttribution
            if (data.mapTileZ !== undefined) root.mapTileZ = data.mapTileZ
            if (data.offline !== undefined) root.offline = !!data.offline
            if (data.radarStale !== undefined) root.radarStale = !!data.radarStale
            if (data.radarTime !== undefined) root.radarTime = data.radarTime
            if (data.radarTimeLabel !== undefined) root.radarTimeLabel = data.radarTimeLabel
            if (data.sunrise !== undefined) root.sunrise = data.sunrise
            if (data.sunset !== undefined) root.sunset = data.sunset
            if (data.sunrise24h !== undefined) root.sunrise24h = data.sunrise24h
            if (data.sunset24h !== undefined) root.sunset24h = data.sunset24h
            if (data.moonPhase !== undefined) root.moonPhase = data.moonPhase
            if (data.moonPhaseTR !== undefined) root.moonPhaseTR = data.moonPhaseTR
            if (data.moonPhaseImage !== undefined) root.moonPhaseImage = data.moonPhaseImage
            if (data.moonIllum !== undefined) root.moonIllum = String(data.moonIllum)
            if (data.feelsLikeDesc !== undefined) root.feelsLikeDesc = data.feelsLikeDesc
            if (data.uvLevel !== undefined) root.uvLevel = data.uvLevel
            if (data.uvDesc !== undefined) root.uvDesc = data.uvDesc
            if (data.visibilityDesc !== undefined) root.visibilityDesc = data.visibilityDesc
            if (data.rainLevel !== undefined) root.rainLevel = data.rainLevel
            if (data.rainDesc !== undefined) root.rainDesc = data.rainDesc
            if (data.humidityDesc !== undefined) root.humidityDesc = data.humidityDesc
            if (data.longitude !== undefined) root.longitude = data.longitude
            if (data.sunProgress !== undefined) root.sunProgress = data.sunProgress
            if (data.isDay !== undefined) root.isDay = data.isDay
            if (data.nightProgress !== undefined) root.nightProgress = data.nightProgress
        }
    }
}
