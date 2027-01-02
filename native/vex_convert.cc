/* SPDX-License-Identifier: MIT */
/* CSV -> Vortex via Arrow C++ CSV + Quixote C++ (WriteVortex / ScanVortex). */

#include <arrow/csv/api.h>
#include <arrow/io/api.h>
#include <arrow/table.h>
#include <quixote/arrow.h>
#include <quixote/error.h>
#include <quixote/vortex.h>

#include <cstdio>
#include <cstring>
#include <exception>
#include <memory>
#include <string>
#include <vector>

#include "vex_capi.h"

namespace {

void set_err(char* err_buf, size_t err_buf_len, const char* msg) {
  if (err_buf == nullptr || err_buf_len == 0) {
    return;
  }
  std::snprintf(err_buf, err_buf_len, "%s", msg);
}

void set_err(char* err_buf, size_t err_buf_len, const std::string& msg) {
  set_err(err_buf, err_buf_len, msg.c_str());
}

arrow::Status reject_unsupported(const arrow::Schema& schema) {
  for (int i = 0; i < schema.num_fields(); ++i) {
    const auto& field = schema.field(i);
    const auto& t = field->type();
    switch (t->id()) {
      case arrow::Type::STRUCT:
      case arrow::Type::LIST:
      case arrow::Type::MAP:
        return arrow::Status::Invalid("column ", field->name(),
                                      ": nested type is not supported by "
                                      "the Vortex writer");
      case arrow::Type::LARGE_STRING:
      case arrow::Type::LARGE_BINARY:
        return arrow::Status::Invalid("column ", field->name(),
                                      ": large type reads back as its "
                                      "non-Large form from Vortex");
      default:
        break;
    }
  }
  return arrow::Status::OK();
}

std::vector<std::string> column_names(const arrow::Schema& schema) {
  std::vector<std::string> names;
  names.reserve(static_cast<size_t>(schema.num_fields()));
  for (int i = 0; i < schema.num_fields(); ++i) {
    names.push_back(schema.field(i)->name());
  }
  return names;
}

}  // namespace

extern "C" int vex_convert_csv(const char* input_csv, const char* tmp_vortex, int overwrite,
                               char* err_buf, size_t err_buf_len) {
  if (input_csv == nullptr || tmp_vortex == nullptr) {
    set_err(err_buf, err_buf_len, "vex: null input or output path");
    return 2;
  }
  try {
    auto infile = arrow::io::ReadableFile::Open(input_csv);
    if (!infile.ok()) {
      set_err(err_buf, err_buf_len,
              std::string("failed to open CSV: ") + infile.status().ToString());
      return 1;
    }

    auto io_context = arrow::io::default_io_context();
    auto read_options = arrow::csv::ReadOptions::Defaults();
    auto parse_options = arrow::csv::ParseOptions::Defaults();
    auto convert_options = arrow::csv::ConvertOptions::Defaults();

    auto reader = arrow::csv::TableReader::Make(io_context, infile.ValueOrDie(), read_options,
                                                parse_options, convert_options);
    if (!reader.ok()) {
      set_err(err_buf, err_buf_len,
              std::string("failed to parse CSV ") + input_csv + ": " + reader.status().ToString());
      return 1;
    }
    auto table_result = reader.ValueOrDie()->Read();
    if (!table_result.ok()) {
      set_err(
          err_buf, err_buf_len,
          std::string("failed to read CSV ") + input_csv + ": " + table_result.status().ToString());
      return 1;
    }
    auto table = table_result.ValueOrDie();
    auto schema_check = reject_unsupported(*table->schema());
    if (!schema_check.ok()) {
      set_err(err_buf, err_buf_len, schema_check.ToString());
      return 1;
    }

    auto runtime = quixote::Runtime::Make({2, 1, 64ULL << 20});
    quixote::Session session(runtime, 16ULL << 20);

    auto batch_reader = std::make_shared<arrow::TableBatchReader>(*table);
    auto source = quixote::FromArrow(batch_reader);
    auto query = session.FromSource(source);

    quixote::VortexWriteOptions write_opts{};
    write_opts.overwrite = overwrite != 0;
    quixote::WriteVortex(query, tmp_vortex, write_opts);

    const auto scan = quixote::ScanVortex(session, tmp_vortex);
    auto arrow_out = quixote::ToArrow(scan.Stream());

    int64_t out_rows = 0;
    std::vector<std::string> out_cols;
    std::shared_ptr<arrow::RecordBatch> batch;
    while (true) {
      auto read_st = arrow_out->ReadNext(&batch);
      if (!read_st.ok()) {
        set_err(
            err_buf, err_buf_len,
            std::string("failed to read back Vortex ") + tmp_vortex + ": " + read_st.ToString());
        return 1;
      }
      if (batch == nullptr) {
        break;
      }
      if (out_cols.empty()) {
        out_cols = column_names(*batch->schema());
      }
      out_rows += batch->num_rows();
    }
    if (!arrow_out->Close().ok()) {
      set_err(err_buf, err_buf_len, "failed to close Vortex read-back stream");
      return 1;
    }

    const int64_t in_rows = table->num_rows();
    if (out_rows != in_rows) {
      set_err(err_buf, err_buf_len,
              "round-trip row count mismatch: wrote " + std::to_string(in_rows) + ", read back " +
                  std::to_string(out_rows));
      return 1;
    }
    const auto in_cols = column_names(*table->schema());
    if (in_cols != out_cols) {
      set_err(err_buf, err_buf_len, "round-trip schema column name mismatch");
      return 1;
    }

    session.Close();
    runtime->Close();
    return 0;
  } catch (const quixote::EngineError& e) {
    set_err(err_buf, err_buf_len, e.what());
    return 1;
  } catch (const std::exception& e) {
    set_err(err_buf, err_buf_len, e.what());
    return 1;
  }
}