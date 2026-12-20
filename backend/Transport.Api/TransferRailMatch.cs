using System.Globalization;
using System.Text.Json;

namespace GreenWay;

public sealed record TransferRailMatch(string TrainNo, string BoardId, DateTimeOffset Departure,
    bool? Suspended, int Direction, string? AlightId = null, DateTimeOffset? AlightDeparture = null,
    DateTimeOffset? AlightArrival = null, DateOnly? OriginDay = null);

public static class TransferRailTimetable
{
    static readonly TimeSpan Taipei = TimeSpan.FromHours(8);

    public static TransferRailMatch[] Find(JsonElement data, DateOnly day, TransferService service)
    {
        if (!data.TryGetProperty("TrainTimetables", out var table) || table.ValueKind != JsonValueKind.Array)
            throw new InvalidDataException("TDX train timetable missing");
        var matches = new List<TransferRailMatch>();
        var requested = service.ServiceNumber?.Trim();
        var knownNumber = !string.IsNullOrEmpty(requested) && requested.All(char.IsAsciiDigit);
        if (!knownNumber && service.Arrival == null) return [];
        var start = new DateTimeOffset(day.ToDateTime(TimeOnly.MinValue), Taipei);
        foreach (var train in table.EnumerateArray())
        {
            if (!train.TryGetProperty("TrainInfo", out var info) ||
                !train.TryGetProperty("StopTimes", out var stops) || stops.ValueKind != JsonValueKind.Array)
                continue;
            var trainNo = Text(info, "TrainNo");
            if (trainNo.Length == 0 || knownNumber && requested != trainNo) continue;
            DateTimeOffset? board = null, last = null;
            string? station = null;
            int? boardFlag = null;
            foreach (var stop in stops.EnumerateArray())
            {
                var arrival = StopTime(Text(stop, "ArrivalTime"), start, last);
                var departure = StopTime(Text(stop, "DepartureTime"), start, arrival ?? last);
                last = departure ?? arrival ?? last;
                if (board.HasValue && Station(Text(stop, "StationName"), service.Alight.Label) &&
                    (service.Arrival == null || arrival.HasValue && SameMinute(arrival.Value, service.Arrival.Value)))
                {
                    var flags = new[] { Number(info, "SuspendedFlag"), boardFlag, Number(stop, "SuspendedFlag") };
                    bool? suspended = flags.Contains(1) ? true : flags.All(flag => flag == 0) ? false : null;
                    matches.Add(new(trainNo, station!, board.Value, suspended, Number(info, "Direction") ?? -1,
                        Text(stop, "StationID"), departure, arrival, day));
                    break;
                }
                if (departure.HasValue && SameMinute(departure.Value, service.Departure) &&
                    Station(Text(stop, "StationName"), service.Board.Label) && Text(stop, "StationID") is { Length: > 0 } id)
                {
                    board = departure;
                    station = id;
                    boardFlag = Number(stop, "SuspendedFlag");
                }
            }
        }
        return matches.ToArray();
    }

    public static TransferObservation? Live(TransferRailMatch match, IEnumerable<RailRow> rows, DateTimeOffset now)
    {
        if (match.Suspended != false) return null;
        var row = rows.Where(row => row.TrainNo == match.TrainNo && row.StationId == match.BoardId &&
            row.UpdatedAt >= now.AddSeconds(-90) && row.UpdatedAt <= now.AddSeconds(15) &&
            row.DelayMinutes is >= 0 and <= 480 &&
            (row.Direction == null || match.Direction == -1 || row.Direction == match.Direction) &&
            StopTime(row.Scheduled ?? "", new DateTimeOffset(match.Departure.Date, Taipei), null) is { } scheduled &&
            scheduled.ToOffset(Taipei).TimeOfDay.Hours == match.Departure.ToOffset(Taipei).Hour &&
            scheduled.ToOffset(Taipei).Minute == match.Departure.ToOffset(Taipei).Minute)
            .MaxBy(row => row.UpdatedAt);
        return row?.DelayMinutes is int delay
            ? new(match.Departure.AddMinutes(delay), row.UpdatedAt, "TDX_TRA", true, match.TrainNo) : null;
    }

    static bool SameMinute(DateTimeOffset a, DateTimeOffset b) => a.ToUnixTimeSeconds() / 60 == b.ToUnixTimeSeconds() / 60;

    internal static DateTimeOffset? StopTime(string text, DateTimeOffset start, DateTimeOffset? previous)
    {
        if (text.Length is not (5 or 8) || text[2] != ':' ||
            !int.TryParse(text.AsSpan(0, 2), NumberStyles.None, CultureInfo.InvariantCulture, out var hour) ||
            !int.TryParse(text.AsSpan(3, 2), NumberStyles.None, CultureInfo.InvariantCulture, out var minute) ||
            hour > 29 || minute > 59) return null;
        var value = start.AddMinutes(hour * 60 + minute);
        return previous.HasValue && previous.Value - value > TimeSpan.FromHours(12) ? value.AddDays(1) : value;
    }

    internal static bool Station(string official, string? planned)
    {
        static string Normalize(string? value) => (value ?? "").Trim().Replace('台', '臺')
            .Replace("臺鐵", "").Replace("車站", "").Replace(" ", "").TrimEnd('站');
        return Normalize(official) is { Length: > 0 } name && name == Normalize(planned);
    }

    static string Text(JsonElement row, string key) => row.TryGetProperty(key, out var value)
        ? value.ValueKind == JsonValueKind.Object ? Text(value, "Zh_tw") : value.ToString() : "";
    static int? Number(JsonElement row, string key) => int.TryParse(Text(row, key), out var value) ? value : null;
}
