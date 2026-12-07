///|
fn bucket_tuples(
  buckets : Array[CodeFrequencyBucket],
) -> Array[(String, String, Int64)] {
  buckets.map(fn(bucket) { (bucket.start_date, bucket.end_date, bucket.value) })
}

///|
test "aggregate_code_frequency groups exact 7-day windows in chronological order" {
  let data : CodeFrequency = Map([
    ("2026-01-14", -5),
    ("2026-01-01", 10),
    ("2026-01-02", 0),
    ("2026-01-03", -3),
    ("2026-01-04", 0),
    ("2026-01-05", 5),
    ("2026-01-06", 0),
    ("2026-01-07", 0),
    ("2026-01-08", 0),
    ("2026-01-09", 0),
    ("2026-01-10", 0),
    ("2026-01-11", -10),
    ("2026-01-12", 0),
    ("2026-01-13", 0),
  ])
  assert_eq(bucket_tuples(aggregate_code_frequency(data)), [
    ("2026-01-01", "2026-01-07", 12L),
    ("2026-01-08", "2026-01-14", -15L),
  ])
}

///|
test "aggregate_code_frequency aligns trailing bucket to 7 days when length is not a multiple of 7" {
  let data : CodeFrequency = Map([
    ("2026-01-01", 2),
    ("2026-01-02", 3),
    ("2026-01-03", 0),
    ("2026-01-04", 10),
    ("2026-01-05", 0),
    ("2026-01-06", -4),
    ("2026-01-07", 0),
    ("2026-01-08", 0),
    ("2026-01-09", 1),
  ])
  assert_eq(bucket_tuples(aggregate_code_frequency(data)), [
    ("2026-01-01", "2026-01-02", 5L),
    ("2026-01-03", "2026-01-09", 7L),
  ])
}

///|
test "aggregate_code_frequency handles empty and short ranges" {
  assert_eq(bucket_tuples(aggregate_code_frequency(Map([]))), [])
  let short : CodeFrequency = Map([("2026-01-01", 0), ("2026-01-02", -8)])
  assert_eq(bucket_tuples(aggregate_code_frequency(short)), [
    ("2026-01-01", "2026-01-02", -8L),
  ])
}

///|
test "format_bucket_tooltip formats single-day and multi-day ranges" {
  inspect(
    format_bucket_tooltip({
      start_date: "2026-01-01",
      end_date: "2026-01-07",
      value: 42L,
    }),
    content="2026-01-01 ~ 2026-01-07: +42",
  )
  inspect(
    format_bucket_tooltip({
      start_date: "2026-01-08",
      end_date: "2026-01-14",
      value: -7L,
    }),
    content="2026-01-08 ~ 2026-01-14: -7",
  )
  inspect(
    format_bucket_tooltip({
      start_date: "2026-01-15",
      end_date: "2026-01-15",
      value: 0L,
    }),
    content="2026-01-15: 0",
  )
}
