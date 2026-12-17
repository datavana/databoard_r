#
# Test result extraction from API response bodies
#

library(testthat)
library(databoard)

# The response body of a single (non-chunked) task. `result` is an object with
# an `answers` array.
single_body <- list(
  state   = "SUCCESS",
  task_id = "abc",
  result  = list(
    answers = list(
      list(llm_result = "x", llm_status = NULL, llm_tokens = 1),
      list(llm_result = "y", llm_status = NULL, llm_tokens = 2)
    ),
    legacy = TRUE
  )
)

# The response body of a batch (chunked) task, e.g. a parse task. `result` is
# an array of entries, each with a `state` and a `result` record.
batch_body <- list(
  state   = "FAILURE",
  task_id = "g1",
  result  = list(
    list(
      state  = "FAILURE",
      result = list(db_result = NULL, db_status = "No module named 'DHParser'")
    )
  )
)

# A crashed batch entry carries a `msg` instead of a `result`.
crash_body <- list(
  state   = "FAILURE",
  task_id = "g2",
  result  = list(
    list(state = "FAILURE", msg = "worker exploded")
  )
)

test_that("da_answers_get handles the single-task result shape", {
  answers <- databoard:::da_answers_get(single_body)
  expect_equal(length(answers), 2L)
  expect_equal(answers[[1]]$llm_result, "x")
})

test_that("da_answers_get handles the batch result shape", {
  answers <- databoard:::da_answers_get(batch_body)
  expect_equal(length(answers), 1L)
  expect_equal(answers[[1]]$db_status, "No module named 'DHParser'")
})

test_that("da_answers_get handles data frame entries (jsonlite output)", {
  body <- list(
    state   = "FAILURE",
    task_id = "g3",
    result  = data.frame(state = "FAILURE", stringsAsFactors = FALSE)
  )
  body$result$result <- list(list(db_result = NA, db_status = "boom"))

  answers <- databoard:::da_answers_get(body)
  expect_equal(length(answers), 1L)
  expect_equal(answers[[1]]$db_status, "boom")

  result <- databoard:::da_answers_bind(answers)
  expect_equal(result$db_status, "boom")
})

test_that("da_answers_get returns NULL for a crashed batch entry", {
  expect_null(databoard:::da_answers_get(crash_body))
})

test_that("da_records_get unrolls data frames (jsonlite output)", {
  df <- data.frame(a = c("x", "y"), b = c(1L, 2L), stringsAsFactors = FALSE)
  records <- databoard:::da_records_get(df)
  expect_equal(length(records), 2L)
  expect_equal(records[[2]]$a, "y")
  expect_equal(records[[2]]$b, 2L)
})

test_that("da_is_entries distinguishes entries from single answers", {
  expect_true(databoard:::da_is_entries(batch_body$result))
  expect_false(databoard:::da_is_entries(single_body$result))
})

test_that("da_errors_get surfaces the db_status of a failed parse", {
  expect_equal(
    databoard:::da_errors_get(batch_body),
    "No module named 'DHParser'"
  )
})

test_that("da_errors_get surfaces a crashed entry's msg", {
  expect_equal(databoard:::da_errors_get(crash_body), "worker exploded")
})

test_that("da_errors_get returns NULL when there is no error", {
  expect_null(databoard:::da_errors_get(single_body))
})

test_that("answers build into a tibble with NULLs turned into NA", {
  answers <- databoard:::da_answers_get(batch_body)
  result <- databoard:::da_answers_bind(answers)
  expect_s3_class(result, "tbl_df")
  expect_named(result, c("db_result", "db_status"))
  expect_true(is.na(result$db_result))
  expect_equal(result$db_status, "No module named 'DHParser'")
})
