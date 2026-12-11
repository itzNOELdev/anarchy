#pragma once
#include <hyprland/src/helpers/memory/Memory.hpp>
#include <hyprland/src/render/pass/PassElement.hpp>

class CAnarchyFloatingHyprBar;

class CAnarchyFloatingBarPassElement : public IPassElement {
public:
  struct SBarData {
    WP<CAnarchyFloatingHyprBar> deco;
    float a = 1.F;
  };

  CAnarchyFloatingBarPassElement(const SBarData &data_);
  virtual ~CAnarchyFloatingBarPassElement() = default;

  virtual std::vector<UP<IPassElement>> draw(Render::CRenderContext &ctx) override;
  virtual bool needsLiveBlur(Render::CRenderContext &) override;
  virtual bool needsPrecomputeBlur(Render::CRenderContext &) override;
  virtual std::optional<CBox> boundingBox(Render::CRenderContext &ctx) override;

  virtual const char *passName() override { return "CAnarchyFloatingBarPassElement"; }

  virtual ePassElementType type() override { return EK_CUSTOM; }

private:
  SBarData data;
};
