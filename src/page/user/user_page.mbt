// Copyright 2025 International Digital Economy Academy
// 
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
// 
// http://www.apache.org/licenses/LICENSE-2.0
// 
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

///|
impl @json.FromJson for Profile with fn from_json(json : Json, path) {
  match json {
    {
      "modules": Array(modules),
      "username": String(username),
      "avatar_url"? : avatar_url,
      ..
    } => {
      let decoded_modules = []
      for x in modules {
        match x {
          { "name": String(name), "version": String(version), .. } =>
            decoded_modules.push({
              name,
              version,
              yanked: @util.decode_yanked(x),
            })
          _ => raise JsonDecodeError((path, "failed to decode \{Repr(x)}"))
        }
      }
      let avatar_url = match avatar_url {
        Some(String(url)) => url
        _ => ""
      }
      { username, avatar_url, modules: decoded_modules, }
    }
    _ => raise JsonDecodeError((path, "failed to decode json \{Repr(json)}"))
  }
}

///|
impl @json.FromJson for CodeFrequencyResponse with fn from_json(
  json : Json,
  path,
) {
  match json {
    Object(dict) => {
      let result = Map([])
      for k, v in dict {
        match v {
          Number(i, ..) => result[k] = i.to_int()
          _ => raise JsonDecodeError((path, "failed to decode \{Repr(v)}"))
        }
      }
      { data: result, }
    }
    _ => raise JsonDecodeError((path, "failed to decode \{Repr(json)}"))
  }
}

///|
type CodeFrequency = Map[String, Int32]

///|
#derive(Eq)
priv struct CodeFrequencyResponse {
  data : CodeFrequency
}

///|
#derive(Eq)
priv struct PublishedModule {
  name : String
  version : String
  yanked : String?
}

///|
#derive(Eq)
priv struct Profile {
  username : String
  avatar_url : String
  modules : Array[PublishedModule]
}

///|
using @html {div, h1, h2, text, a, span, img, nothing}

///|
fn first_char_upper_or(value : String, fallback : String) -> String {
  if value == "" {
    fallback
  } else {
    let end = value.offset_of_nth_char(1).unwrap_or(value.length())
    value.exact_view(end~).to_owned().to_upper()
  }
}

///|
fn suffix_after_n_chars_or(
  value : String,
  n : Int32,
  fallback : String,
) -> String {
  if n <= 0 {
    value
  } else if value.iter().count() < n {
    fallback
  } else {
    let start = value.offset_of_nth_char(n).unwrap_or(value.length())
    value.exact_view(start~).to_owned()
  }
}

///|
fn profile(profile : Status[Profile]) -> Html {
  match profile {
    Failed(_) => @view.load_failed("user")
    Pending => @view.skeleton_profile()
    Loaded({ username, avatar_url, .. }) =>
      div(class="flex flex-col items-center text-center animate-fade-in") <| [
        if avatar_url == "" {
          // Default avatar placeholder
          let initial = first_char_upper_or(username, "U")
          div(
            class="w-32 h-32 rounded-full bg-gradient-to-br from-blue-400 to-purple-500 flex items-center justify-center mb-4 border-4 border-white dark:border-zinc-800 shadow-lg",
            span(class="text-white text-4xl font-bold", initial),
          )
        } else {
          img(
            class="w-32 h-32 rounded-full object-cover mb-4 border-4 border-white dark:border-zinc-800 shadow-lg",
            src=avatar_url,
          )
        },
        h1(
          class="text-3xl font-bold text-gray-800 dark:text-slate-200",
          username,
        ),
      ]
  }
}

///|
fn published_modules(profile : Status[Profile]) -> Html {
  match profile {
    Failed(_) => @view.load_failed("published modules")
    Pending => @view.skeleton_published_modules(6)
    Loaded({ modules: module_list, .. }) => {
      if module_list.length() == 0 {
        return div(
          class="p-8 text-center text-gray-500 dark:text-gray-400",
          "No published modules yet",
        )
      }
      div(class="animate-fade-in") <| [
        h2(
          class="text-2xl font-semibold mb-6 text-gray-800 dark:text-slate-200",
          "Published Modules",
        ),
        div(
          class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4",
          module_list.map(fn(module_info) {
            let { name, version, yanked, } = module_info
            // Extract module name (part after '/')
            let display_name = match name.split("/").to_array() {
              parts if parts.length() == 2 => parts[1].to_owned()
              _ => name
            }
            div(
              class="group border border-gray-200 dark:border-zinc-800 rounded-lg p-4 bg-white dark:bg-zinc-900 hover:border-blue-200 dark:hover:border-blue-900 hover:shadow-md transition-all duration-200",
            ) <| [
              div(class="flex flex-col h-full") <| [
                a(
                  href="/docs/\{name}@\{version}",
                  class="text-lg font-bold text-gray-900 dark:text-slate-50 group-hover:text-blue-600 dark:group-hover:text-blue-300 mb-3 transition-colors",
                  display_name,
                ),
                @view.deprecation_notice(yanked),
                div(class="mt-auto flex justify-end") <| [
                  span(
                    class="inline-flex items-center px-2 py-1 rounded text-xs font-medium bg-blue-50 dark:bg-blue-950 text-blue-700 dark:text-indigo-400",
                    "v\{version}",
                  ),
                ],
              ],
            ]
          }),
        ),
      ]
    }
  }
}

///|
const CODE_FREQUENCY_BUCKET_DAYS : Int32 = 7

///|
priv struct CodeFrequencyBucket {
  start_date : String
  end_date : String
  value : Int64
}

///|
fn aggregate_code_frequency(data : CodeFrequency) -> Array[CodeFrequencyBucket] {
  let entries = data.to_array()
  if entries.is_empty() {
    return []
  }
  entries.sort_by(fn(a, b) { a.0.compare(b.0) })
  let len = entries.length()
  let buckets = []
  let remainder = len % CODE_FREQUENCY_BUCKET_DAYS
  // Align 7-day buckets to the latest date so the rightmost bar always covers
  // a full 7-day window when at least 7 days are present.
  let mut start = 0
  let mut next_end = if remainder > 0 {
    remainder
  } else {
    CODE_FREQUENCY_BUCKET_DAYS
  }
  while start < len {
    let mut sum = 0L
    for j in start..<next_end {
      sum += entries[j].1.to_int64()
    }
    buckets.push({
      start_date: entries[start].0,
      end_date: entries[next_end - 1].0,
      value: sum,
    })
    start = next_end
    next_end += CODE_FREQUENCY_BUCKET_DAYS
  }
  buckets
}

///|
fn format_signed_delta(value : Int64) -> String {
  if value > 0L {
    "+\{value}"
  } else {
    value.to_string()
  }
}

///|
fn format_bucket_tooltip(bucket : CodeFrequencyBucket) -> String {
  let delta = format_signed_delta(bucket.value)
  if bucket.start_date == bucket.end_date {
    "\{bucket.start_date}: \{delta}"
  } else {
    "\{bucket.start_date} ~ \{bucket.end_date}: \{delta}"
  }
}

///|
fn code_frequency(code_frequency : Status[CodeFrequencyResponse]) -> Html {
  match code_frequency {
    Failed(_) => @view.load_failed("code frequency")
    Pending => @view.skeleton_code_frequency()
    Loaded({ data, }) => {
      let buckets = aggregate_code_frequency(data)
      if buckets.is_empty() {
        return div(
          class="my-6 text-sm text-gray-500 dark:text-gray-400",
          "No code frequency data",
        )
      }

      // find max absolute value for symmetric scaling
      let mut max_abs = 1L
      for bucket in buckets {
        let abs_v = if bucket.value < 0L { -bucket.value } else { bucket.value }
        if abs_v > max_abs {
          max_abs = abs_v
        }
      }
      let bars = buckets.map(fn(bucket) {
        let value = bucket.value
        let date_label = suffix_after_n_chars_or(
          bucket.end_date,
          5,
          bucket.end_date,
        )
        let abs_v = if value < 0L { -value } else { value }
        // target max bar segment height (one side) = 70px (leave padding)
        let h = if value == 0L {
          2
        } else {
          (abs_v * 70L / max_abs).to_int().max(3)
        }
        let color = if value > 0L {
          "bg-green-500"
        } else if value < 0L {
          "bg-red-500"
        } else {
          "bg-gray-400 dark:bg-gray-700"
        }
        let bar = if value == 0L {
          // small line on baseline
          div(
            class="absolute inset-x-0 h-[2px] -translate-y-1/2 top-1/2 bg-gray-400 dark:bg-gray-700 rounded",
            nothing,
          )
        } else if value > 0L {
          // grow upward from baseline
          div(
            class="\{color} absolute inset-x-0 rounded-t-sm",
            style=["height:\{h}px;", "bottom:50%;"],
            nothing,
          )
        } else {
          // grow downward from baseline
          div(
            class="\{color} absolute inset-x-0 rounded-b-sm",
            style=["height:\{h}px;", "top:50%;"],
            nothing,
          )
        }
        let value_class = if value > 0L {
          "text-green-600 dark:text-green-300"
        } else if value < 0L {
          "text-red-600 dark:text-red-400"
        } else {
          "text-gray-500 dark:text-gray-400"
        }
        div(
          class="flex flex-col items-center flex-1 min-w-10 pb-1 rounded-md hover:bg-gray-100/60 dark:hover:bg-zinc-800/40 transition-colors",
          title=format_bucket_tooltip(bucket),
        ) <| [
          // graph area
          div(class="relative h-40 w-4 sm:w-5") <| [
            // baseline
            div(
              class="absolute left-0 right-0 top-1/2 h-px bg-gray-300 dark:bg-gray-800",
              nothing,
            ),
            bar,
          ],
          // value
          span(
            class="text-[9px] sm:text-[10px] mt-1 font-mono whitespace-nowrap \{value_class}",
          ) <| [
            text(format_signed_delta(value)),
          ],
          // date
          span(
            class="text-[9px] sm:text-[10px] mt-0.5 whitespace-nowrap text-gray-700 dark:text-slate-300",
            date_label,
          ),
        ]
      })
      div(class="animate-fade-in") <| [
        h2(
          class="text-2xl font-semibold mb-6 text-gray-800 dark:text-slate-200",
          "Code Frequency",
        ),
        div(
          class="bg-white dark:bg-zinc-900 rounded-xl border px-4 sm:px-6 lg:px-8 pb-6 pt-6 sm:pt-8 lg:pt-10",
        ) <| [
          // grid background
          div(class="relative overflow-hidden") <| [
            div(
              class="absolute inset-0 flex flex-col justify-between h-40 pointer-events-none",
            ) <| [
              div(
                class="border-t border-dashed border-gray-200 dark:border-zinc-800",
                nothing,
              ),
              div(
                class="border-t border-dashed border-gray-200 dark:border-zinc-800",
                nothing,
              ),
              div(
                class="border-t border-dashed border-gray-300 dark:border-zinc-700",
                nothing,
              ), // center line slightly darker
              div(
                class="border-t border-dashed border-gray-200 dark:border-zinc-800",
                nothing,
              ),
              div(
                class="border-t border-dashed border-gray-200 dark:border-zinc-800",
                nothing,
              ),
            ],
            div(class="flex flex-row-reverse overflow-x-auto pb-2") <| [
              div(
                class="flex items-end justify-between gap-1 min-w-max w-full shrink-0",
                bars,
              ),
            ],
          ],
          div(class="flex flex-wrap items-center gap-2 sm:gap-4 mt-4 text-xs") <| [
            div(class="flex items-center") <| [
              div(class="bg-green-500 w-4 h-2 rounded-sm mr-1", nothing),
              text("Added"),
            ],
            div(class="flex items-center") <| [
              div(class="bg-red-500 w-4 h-2 rounded-sm mr-1", nothing),
              text("Removed"),
            ],
            div(class="flex items-center") <| [
              div(
                class="bg-gray-400 dark:bg-gray-700 w-4 h-[2px] mr-1",
                nothing,
              ),
              text("No Change"),
            ],
            span(
              class="ml-auto text-gray-500 dark:text-gray-400",
              "7-day intervals",
            ),
          ],
        ],
      ]
    }
  }
}

///|
pub fn user_page(username : String, app_actions~ : Val[Html]) -> Val[Html] {
  let profile_resource : @rabbita.Resource[Profile] = @rabbita.create_resource(inject => {
    @http.get("/api/v0/user/\{username}").expect_json(inject)
  })
  let today = @util.utc_date_days_ago(0)
  let start_date = @util.utc_date_days_ago(125)
  let frequency_resource : @rabbita.Resource[CodeFrequencyResponse] = @rabbita.create_resource(inject => {
      @http.get(
        "/api/v0/user/\{username}/code-frequency?start_date=\{start_date}&end_date=\{today}",
      ).expect_json(inject)
    },
  )
  profile_resource.view3(frequency_resource, app_actions, fn(
    profile_result,
    frequency_result,
    app_actions,
  ) {
    if profile_result is Failed(error) {
      println(error)
    }
    if frequency_result is Failed(error) {
      println(error)
    }
    @view.page(
      header=@view.navbar(right=app_actions),
      main=div(class="container lg:px-40 px-4 py-6") <| [
        div(class="flex justify-center mb-8", profile(profile_result)),
        div(class="space-y-8") <| [
          code_frequency(frequency_result),
          published_modules(profile_result),
        ],
      ],
      footer=@view.footer(),
    )
  })
}
