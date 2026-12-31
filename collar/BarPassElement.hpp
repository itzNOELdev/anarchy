#pragma once
#include <hyprland/src/helpers/memory/Memory.hpp>
#include <hyprland/src/render/pass/PassElement.hpp>

class CReynardFloatingHyprBar;

class CReynardFloatingBarPassElement : public IPassElement {
public:
  struct SBarData {
    WP<CReynardFloatingHyprBar> deco;
    float a = 1.F;
  };

  CReynardFloatingBarPassElement(const SBarData &data_);
  virtual ~CReynardFloatingBarPassElement() = default;

  virtual std::vector<UP<IPassElement>> draw(Render::CRenderContext &ctx) override;
  virtual bool needsLiveBlur(Render::CRenderContext &) override;
  virtual bool needsPrecomputeBlur(Render::CRenderContext &) override;
  virtual std::optional<CBox> boundingBox(Render::CRenderContext &ctx) override;

  virtual const char *passName() override { return "CReynardFloatingBarPassElement"; }

  virtual ePassElementType type() override { return EK_CUSTOM; }

private:
  SBarData data;
};
